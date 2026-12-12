`timescale 1ns/1ps
module tb_top;
    logic CLOCK_50 = 0;
    logic [3:0] KEY = 4'hF;
    logic [9:0] SW  = 10'b0;
    wire  [9:0] LEDR;
    wire  [6:0] HEX0, HEX1, HEX2, HEX3, HEX4, HEX5;
    wire FPGA_I2C_SCLK, AUD_XCK, AUD_DACDAT;
    wire FPGA_I2C_SDAT, AUD_DACLRCK, AUD_ADCLRCK, AUD_BCLK;

    // main DUT starts from all rests so the edit/transpose checks are independent of the song
    DE1_SoC #(.TICK_CYCLES(24'd299), .GATE_CYCLES(24'd225), .SONG_FILE("")) dut (
        .CLOCK_50, .KEY, .SW, .LEDR, .HEX0, .HEX1, .HEX2, .HEX3, .HEX4, .HEX5,
        .FPGA_I2C_SCLK, .FPGA_I2C_SDAT, .AUD_XCK, .AUD_DACLRCK, .AUD_ADCLRCK,
        .AUD_BCLK, .AUD_ADCDAT(1'b0), .AUD_DACDAT);
    defparam dut.u_audio.ADV_PERIOD = 10;

    // second DUT with the default SONG_FILE ("song.hex", read from the simulator's working dir):
    // only used to check that reset loads the song
    wire [9:0] LEDR_s;
    wire [6:0] HEX0_s, HEX1_s, HEX2_s, HEX3_s, HEX4_s, HEX5_s;
    wire FPGA_I2C_SCLK_s, AUD_XCK_s, AUD_DACDAT_s;
    wire FPGA_I2C_SDAT_s, AUD_DACLRCK_s, AUD_ADCLRCK_s, AUD_BCLK_s;
    DE1_SoC #(.TICK_CYCLES(24'd299), .GATE_CYCLES(24'd225)) dut_song (
        .CLOCK_50, .KEY(4'hF), .SW({1'b0, SW[8], 8'b0}), .LEDR(LEDR_s),
        .HEX0(HEX0_s), .HEX1(HEX1_s), .HEX2(HEX2_s), .HEX3(HEX3_s), .HEX4(HEX4_s), .HEX5(HEX5_s),
        .FPGA_I2C_SCLK(FPGA_I2C_SCLK_s), .FPGA_I2C_SDAT(FPGA_I2C_SDAT_s), .AUD_XCK(AUD_XCK_s),
        .AUD_DACLRCK(AUD_DACLRCK_s), .AUD_ADCLRCK(AUD_ADCLRCK_s), .AUD_BCLK(AUD_BCLK_s),
        .AUD_ADCDAT(1'b0), .AUD_DACDAT(AUD_DACDAT_s));
    defparam dut_song.u_audio.ADV_PERIOD = 10;

    always #10 CLOCK_50 = ~CLOCK_50;

    integer errors = 0;
    task check(input bit cond, input string msg);
        if (!cond) begin errors++; $display("FAIL: %s  (t=%0t)", msg, $time); end
    endtask

    task press(input int k);
        begin KEY[k] = 0; repeat (6) @(posedge CLOCK_50); KEY[k] = 1; repeat (6) @(posedge CLOCK_50); end
    endtask

    function automatic [7:0] mem(input int i); mem = dut.u_mem.ram[i]; endfunction

    integer n_on, n_pos, n_neg, n_zero_gate_closed, ticks, steps0;

    initial begin
        SW[8] = 1; repeat (6) @(posedge CLOCK_50); SW[8] = 0; repeat (6) @(posedge CLOCK_50);
        check(HEX5 === 7'b1000000 && HEX4 === 7'b1000000, "HEX5-4 show step 00 after reset");
        check(LEDR === 10'd0, "LEDR off in play mode");

        // ---- reset loads song.hex (Minuet in G) into the second DUT ----
        check(dut_song.u_mem.ram[0]   === 8'hCA, "song step 0 = D5");
        check(dut_song.u_mem.ram[1]   === 8'h00, "song step 1 = rest");
        check(dut_song.u_mem.ram[2]   === 8'hC3, "song step 2 = G4");
        check(dut_song.u_mem.ram[96]  === 8'hD3, "song step 96 (m17) = B5");
        check(dut_song.u_mem.ram[126] === 8'hCF, "song step 126 = G5");
        check(dut_song.u_mem.ram[127] === 8'h00, "song step 127 = rest");
        check(HEX1_s === 7'b0011001 && HEX0_s === 7'b0001000, "song DUT shows stored note 4A (D5)");

        // ---- edit mode: write notes ----
        SW[9] = 1; repeat (6) @(posedge CLOCK_50);
        check(LEDR === 10'h3FF, "LEDR on in edit mode");
        SW[6:0] = 7'd60; repeat (6) @(posedge CLOCK_50);
        check(HEX3 === 7'b0110000 && HEX2 === 7'b1000110, "pending note HEX3-2 = 3C");
        press(3);                       // write step 0
        check(mem(0) === 8'h80 + 8'd60, "step0 written {1,60}");
        press(1);                       // next
        check(dut.u_seq.u_dp.step_num === 7'd1, "step 1 after next");
        check(HEX4 === 7'b1111001, "HEX4 shows 1");
        check(HEX0 === 7'b1110111 && HEX1 === 7'b1110111, "empty step shows __");
        SW[6:0] = 7'd64; repeat (6) @(posedge CLOCK_50); press(3);
        press(1); SW[6:0] = 7'd67; repeat (6) @(posedge CLOCK_50); press(3);
        check(mem(1) === 8'h80 + 8'd64 && mem(2) === 8'h80 + 8'd67, "steps 1,2 written");
        press(2);                       // prev -> step 1
        check(dut.u_seq.u_dp.step_num === 7'd1, "step 1 after prev");
        press(0);                       // delete step 1
        check(mem(1) === 8'd64, "delete keeps note bits, clears enable");
        check(HEX0 === 7'b1110111, "deleted step shows __");
        press(2); press(2);             // wrap 0 -> 127
        check(dut.u_seq.u_dp.step_num === 7'd127, "wrap 0->127");
        check(HEX5 === 7'b1111000 && HEX4 === 7'b0001110, "HEX5-4 show step 7F");
        press(1);                       // wrap back to 0
        check(dut.u_seq.u_dp.step_num === 7'd0, "wrap 127->0");

        // ---- transpose in play/pause mode ----
        SW[9] = 0; repeat (6) @(posedge CLOCK_50);
        press(1);                       // transpose up (128 steps)
        repeat (150) @(posedge CLOCK_50);
        check(mem(0) === 8'h80 + 8'd61, "transpose up step0");
        check(mem(1) === 8'd65,         "transpose up keeps disabled step disabled");
        check(mem(2) === 8'h80 + 8'd68, "transpose up step2");
        check(mem(5) === 8'd1,          "transpose up on empty step (note 0 -> 1, en 0)");
        press(2);                       // transpose down
        repeat (150) @(posedge CLOCK_50);
        check(mem(0) === 8'h80 + 8'd60 && mem(2) === 8'h80 + 8'd67 && mem(5) === 8'd0, "transpose down restores");
        press(2); repeat (150) @(posedge CLOCK_50);
        check(mem(5) === 8'd0, "transpose down clamps at 0");

        // ---- playback ----
        n_on = 0; n_pos = 0; n_neg = 0;
        press(0);                       // play
        check(dut.playing === 1'b1, "playing after play toggle");
        repeat (3) begin : steps
            // watch one full step period
            repeat (300) begin
                @(posedge CLOCK_50);
                if (dut.note_on) begin
                    n_on++;
                    if (dut.audio_out ===  24'sh100000) n_pos++;
                    if (dut.audio_out === -24'sh100000) n_neg++;
                end else check(dut.audio_out === 24'sd0, "silent when note_on = 0");
            end
        end
        $display("step=%0d note_on cycles=%0d pos=%0d neg=%0d", dut.u_seq.u_dp.step_num, n_on, n_pos, n_neg);
        check(dut.u_seq.u_dp.step_num >= 7'd2, "sequencer advanced while playing");
        check(n_pos > 0 && n_neg > 0, "square wave has both polarities");
        press(0);                       // pause
        check(dut.playing === 1'b0, "paused");

        // ---- gate timing: restart at known point ----
        begin : gate_check
            integer open_cycles, k;
            // go back to step 0 via edit mode, then play, count gate-open cycles in first step
            SW[9] = 1; repeat (6) @(posedge CLOCK_50);
            while (dut.u_seq.u_dp.step_num != 0) press(2);   // prev: only a few steps back
            SW[9] = 0; repeat (6) @(posedge CLOCK_50);
            fork press(0); join_none
            @(posedge dut.playing);
            open_cycles = 0;
            for (k = 0; k < 290; k++) begin @(posedge CLOCK_50); if (dut.note_on && dut.u_seq.u_dp.step_num == 0) open_cycles++; end
            $display("gate-open cycles in first step = %0d (expect ~225)", open_cycles);
            check(open_cycles > 215 && open_cycles < 235, "first step gets 75% gate after play");
        end

        if (errors == 0) $display("ALL TESTS PASSED"); else $display("%0d FAILURES", errors);
        $finish;
    end
endmodule
