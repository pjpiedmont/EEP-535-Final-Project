`timescale 1ns/1ps
// Needs the altera_mf simulation library (altsyncram) and ram128x8.mif in the simulation
// working directory. The checks do not depend on the .mif contents: expected values are
// computed from what each step holds before it is tested.
module tb_top;
    logic CLOCK_50 = 0;
    logic [3:0] KEY = 4'hF;
    logic [9:0] SW  = 10'b0;
    wire  [9:0] LEDR;
    wire  [6:0] HEX0, HEX1, HEX2, HEX3, HEX4, HEX5;
    wire FPGA_I2C_SCLK, AUD_XCK, AUD_DACDAT;
    wire FPGA_I2C_SDAT, AUD_DACLRCK, AUD_ADCLRCK, AUD_BCLK;

    DE1_SoC #(.TICK_CYCLES(24'd299), .GATE_CYCLES(24'd225)) dut (
        .CLOCK_50, .KEY, .SW, .LEDR, .HEX0, .HEX1, .HEX2, .HEX3, .HEX4, .HEX5,
        .FPGA_I2C_SCLK, .FPGA_I2C_SDAT, .AUD_XCK, .AUD_DACLRCK, .AUD_ADCLRCK,
        .AUD_BCLK, .AUD_ADCDAT(1'b0), .AUD_DACDAT);
    defparam dut.u_audio.ADV_PERIOD = 10;

    always #10 CLOCK_50 = ~CLOCK_50;

    localparam logic [6:0] BLANK = 7'b1111111, UNDERSCORE = 7'b1110111;
    localparam int KEY_WRITE = 0, KEY_DELETE = 3, KEY_NEXT = 1, KEY_PREV = 2, KEY_PLAY = 0;
    localparam int TRANSPOSE_WAIT = 300;   // 128 steps x (S_READ + S_WRITE) + margin

    integer errors = 0;
    task check(input bit cond, input string msg);
        if (!cond) begin errors++; $display("FAIL: %s  (t=%0t)", msg, $time); end
    endtask

    task press(input int k);
        begin KEY[k] = 0; repeat (6) @(posedge CLOCK_50); KEY[k] = 1; repeat (6) @(posedge CLOCK_50); end
    endtask

    function automatic [7:0] mem(input int i);
        mem = dut.u_mem.u_ram.altsyncram_component.m_default.altsyncram_inst.mem_data[i];
    endfunction
    // expected entry after a transpose: note +/-1 clamped to 0..127, enable bit unchanged
    function automatic [7:0] t_up(input [7:0] v);
        t_up = {v[7], (v[6:0] == 7'd127) ? 7'd127 : v[6:0] + 7'd1};
    endfunction
    function automatic [7:0] t_down(input [7:0] v);
        t_down = {v[7], (v[6:0] == 7'd0) ? 7'd0 : v[6:0] - 7'd1};
    endfunction

    integer n_on, n_pos, n_neg, nonzero;
    logic [7:0] snap [0:127];

    // the transposer must never run while the (synchronized) mode switch says edit
    bit busy_in_edit = 0;
    always @(posedge CLOCK_50) if (dut.mode && dut.transposer_busy) busy_in_edit = 1;

    initial begin
        SW[8] = 1; repeat (6) @(posedge CLOCK_50); SW[8] = 0; repeat (6) @(posedge CLOCK_50);
        check(HEX5 === 7'b1000000 && HEX4 === 7'b1000000, "HEX5-4 show step 00 after reset");
        check(HEX3 === BLANK && HEX2 === BLANK, "HEX3-2 blank in play mode");

        nonzero = 0;
        for (int i = 0; i < 128; i++) if (mem(i) !== 8'h00) nonzero++;
        check(nonzero > 0, "RAM initialized from ram128x8.mif (is the .mif in the sim directory?)");
        check(HEX1 === (mem(0)[7] ? HEX1 : UNDERSCORE) && HEX0 === (mem(0)[7] ? HEX0 : UNDERSCORE),
              "step 0 display matches enable bit");

        // ---- edit mode: write notes ----
        SW[9] = 1; repeat (6) @(posedge CLOCK_50);
        SW[6:0] = 7'd60; repeat (6) @(posedge CLOCK_50);
        check(HEX3 === 7'b0110000 && HEX2 === 7'b1000110, "pending note HEX3-2 = 3C");
        press(KEY_WRITE);                       // write step 0
        check(mem(0) === 8'h80 + 8'd60, "step0 written {1,60}");
        check(HEX1 === 7'b0110000 && HEX0 === 7'b1000110, "HEX1-0 show stored 3C");
        press(KEY_NEXT);
        check(dut.u_seq.step_sequencer_datapath0.step_num === 7'd1, "step 1 after next");
        check(HEX4 === 7'b1111001, "HEX4 shows 1");
        SW[6:0] = 7'd64; repeat (6) @(posedge CLOCK_50); press(KEY_WRITE);
        press(KEY_NEXT); SW[6:0] = 7'd67; repeat (6) @(posedge CLOCK_50); press(KEY_WRITE);
        check(mem(1) === 8'h80 + 8'd64 && mem(2) === 8'h80 + 8'd67, "steps 1,2 written");
        press(KEY_PREV);                        // prev -> step 1
        check(dut.u_seq.step_sequencer_datapath0.step_num === 7'd1, "step 1 after prev");
        press(KEY_DELETE);                      // delete step 1
        check(mem(1) === 8'd64, "delete keeps note bits, clears enable");
        check(HEX1 === UNDERSCORE && HEX0 === UNDERSCORE, "deleted step shows __");
        press(KEY_PREV); press(KEY_PREV);       // wrap 0 -> 127
        check(dut.u_seq.step_sequencer_datapath0.step_num === 7'd127, "wrap 0->127");
        check(HEX5 === 7'b1111000 && HEX4 === 7'b0001110, "HEX5-4 show step 7F");
        press(KEY_NEXT);                        // wrap back to 0
        check(dut.u_seq.step_sequencer_datapath0.step_num === 7'd0, "wrap 127->0");
        check(!busy_in_edit, "KEY1/KEY2 in edit mode never start a transpose");
        check(!dut.playing, "KEY0 in edit mode never starts playback");

        // ---- transpose in play/pause mode (every step, read-modify-write) ----
        SW[9] = 0; repeat (6) @(posedge CLOCK_50);
        for (int i = 0; i < 128; i++) snap[i] = mem(i);
        begin : busy_len                        // transpose up, timing the busy pulse
            integer busy_cycles;
            fork press(KEY_NEXT); join_none
            @(posedge dut.transposer_busy);
            busy_cycles = 0;
            forever begin @(negedge CLOCK_50); if (dut.transposer_busy) busy_cycles++; else break; end
            check(busy_cycles == 256, $sformatf("transposer busy for 128 x (read + write) = 256 cycles (got %0d)", busy_cycles));
            wait fork;
        end
        begin : chk_up
            int bad; bad = 0;
            for (int i = 0; i < 128; i++) if (mem(i) !== t_up(snap[i])) bad++;
            check(bad == 0, $sformatf("transpose up: all 128 steps +1 (%0d wrong)", bad));
        end
        check(mem(0) === 8'h80 + 8'd61 && mem(1) === 8'd65, "transpose up step0/step1 (disabled stays disabled)");
        press(KEY_PREV);                        // transpose down
        repeat (TRANSPOSE_WAIT) @(posedge CLOCK_50);
        begin : chk_down
            int bad; bad = 0;
            for (int i = 0; i < 128; i++) if (mem(i) !== t_down(t_up(snap[i]))) bad++;
            check(bad == 0, $sformatf("transpose down: all 128 steps -1 (%0d wrong)", bad));
        end
        check(dut.transposer_busy === 1'b0, "transposer idle afterwards");

        // ---- playback ----
        n_on = 0; n_pos = 0; n_neg = 0;
        press(KEY_PLAY);
        check(dut.playing === 1'b1, "playing after play toggle");
        repeat (900) begin
            @(posedge CLOCK_50);
            if (dut.note_on) begin
                n_on++;
                if (dut.waveform_out ===  24'sh100000) n_pos++;
                if (dut.waveform_out === -24'sh100000) n_neg++;
            end else check(dut.waveform_out === 24'sd0, "silent when note_on = 0");
        end
        $display("step=%0d note_on cycles=%0d pos=%0d neg=%0d", dut.u_seq.step_sequencer_datapath0.step_num, n_on, n_pos, n_neg);
        check(dut.u_seq.step_sequencer_datapath0.step_num >= 7'd2, "sequencer advanced while playing");
        check(n_pos > 0 && n_neg > 0, "square wave has both polarities");

        // ---- steady state: one step every TICK_CYCLES + 1 clocks, gate open GATE_CYCLES of them ----
        begin : steady
            integer period, open;
            do @(negedge CLOCK_50); while (!dut.step_tick);
            period = 0; open = 0;
            do begin @(negedge CLOCK_50); period++; if (dut.gate_open) open++; end while (!dut.step_tick);
            $display("steady-state step: %0d cycles, gate open %0d", period, open);
            check(period == 300, "step period = TICK_CYCLES + 1 = 300 cycles");
            check(open == 225, "gate open for GATE_CYCLES = 225 cycles of each step");
        end

        press(KEY_PLAY);                        // pause
        check(dut.playing === 1'b0, "paused");

        // ---- switching to edit mode stops playback; leaving it returns to pause ----
        press(KEY_PLAY);
        check(dut.playing === 1'b1, "playing again");
        SW[9] = 1; repeat (6) @(posedge CLOCK_50);
        check(dut.playing === 1'b0, "edit mode stops playback");
        SW[9] = 0; repeat (6) @(posedge CLOCK_50);
        check(dut.playing === 1'b0, "back from edit mode: paused, not playing");
        check(!dut.note_on && dut.waveform_out === 24'sd0, "silent while paused");

        // ---- gate timing: first step after play gets the full 75% gate ----
        begin : gate_check
            integer open_cycles, k;
            SW[9] = 1; repeat (6) @(posedge CLOCK_50);
            while (dut.u_seq.step_sequencer_datapath0.step_num != 0) press(KEY_PREV);
            SW[9] = 0; repeat (6) @(posedge CLOCK_50);
            fork press(KEY_PLAY); join_none
            @(posedge dut.playing);
            open_cycles = 0;
            for (k = 0; k < 290; k++) begin @(posedge CLOCK_50); if (dut.note_on && dut.u_seq.step_sequencer_datapath0.step_num == 0) open_cycles++; end
            $display("gate-open cycles in first step = %0d (expect ~225)", open_cycles);
            check(open_cycles > 215 && open_cycles < 235, "first step gets 75% gate after play");
        end

        // ---- reset does not change the memory ----
        for (int i = 0; i < 128; i++) snap[i] = mem(i);
        SW[8] = 1; repeat (6) @(posedge CLOCK_50); SW[8] = 0; repeat (6) @(posedge CLOCK_50);
        begin : chk_reset
            int bad; bad = 0;
            for (int i = 0; i < 128; i++) if (mem(i) !== snap[i]) bad++;
            check(bad == 0, "reset leaves the sequence unchanged");
        end

        if (errors == 0) $display("ALL TESTS PASSED"); else $display("%0d FAILURES", errors);
        $finish;
    end
endmodule
