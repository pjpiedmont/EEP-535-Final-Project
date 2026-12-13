// Top level: 128-step MIDI step sequencer with square-wave audio. Single clock: CLOCK_50.
//   SW[9]  mode (1 = edit, 0 = play/pause)      SW[8] reset      SW[6:0] note to write
//   KEY0 write / play-pause, KEY3 delete, KEY1 next / transpose up, KEY2 prev / transpose down
//   HEX5-4 step (00-7F), HEX3-2 note from switches (edit mode), HEX1-0 stored note ("__" = rest)
// The sequence lives in an M10K block initialized from ram128x8.mif when the FPGA is
// configured; reset does not reload it.
module DE1_SoC #(
    parameter logic [23:0] TICK_CYCLES = 24'd7_499_999,   // 150 ms per step
    parameter logic [23:0] GATE_CYCLES = 24'd5_625_000    // first 75% of each step
) (
    input  logic        CLOCK_50,
    input  logic [3:0]  KEY,
    input  logic [9:0]  SW,
    output logic [9:0]  LEDR,
    output logic [6:0]  HEX0, HEX1, HEX2, HEX3, HEX4, HEX5,
    // audio codec
    output logic        FPGA_I2C_SCLK,
    inout  wire         FPGA_I2C_SDAT,
    output logic        AUD_XCK,
    inout  wire         AUD_DACLRCK,
    inout  wire         AUD_ADCLRCK,
    inout  wire         AUD_BCLK,
    input  logic        AUD_ADCDAT,
    output logic        AUD_DACDAT
);
    logic clk;
    assign clk = CLOCK_50;

    // convert inputs to control signals -------------------------------------------------------------------------------
    logic       reset, mode;
    logic [6:0] note_in;
    logic [3:0] key_pulse;

    input_conditioner input_conditioner0 (
        // inputs
        .clk,
        .KEY,
        .SW,
        // outputs
        .reset,
        .mode,
        .note_in,
        .key_pulse
    );

    logic next_step, prev_step, write_note_btn, delete_note, play_toggle, transpose_start, transpose_up;

    button_decoder button_decoder0 (
        // inputs
        .mode,
        .btn3(key_pulse[3]),
        .btn2(key_pulse[2]),
        .btn1(key_pulse[1]),
        .btn0(key_pulse[0]),
        // outputs
        .next_step,
        .prev_step,
        .write_note(write_note_btn),
        .delete_note,
        .play_toggle,
        .transpose_start,
        .transpose_up
    );

    // set up sequencer ------------------------------------------------------------------------------------------------
    logic       playing, step_tick;
    logic [6:0] step_num_seq;
    logic [6:0] note_out_seq_w, note_in_seq;
    logic       note_en_seq_w, write_note_seq, note_en_out_seq;
    step_sequencer step_sequencer0 (
        // inputs
        .clk,
        .reset,
        .step_tick,
        .mode,
        .next_step,
        .prev_step,
        .add_note(write_note_btn),
        .delete_note,
        .play_toggle,
        .current_note(note_out_seq_w),
        .note_in,
        // outputs
        .playing,
        .step_num(step_num_seq),
        .note_out(note_in_seq),
        .note_en(note_en_seq_w),
        .write_note(write_note_seq)
    );

    step_tick_generator step_tick_generator0 (
        // inputs
        .clk,
        .reset,
        .tick_cycles(TICK_CYCLES),
        .playing,
        // outputs
        .step_tick
    );

    // set up transposer -----------------------------------------------------------------------------------------------
    logic [6:0] step_num_trans;
    logic [6:0] note_in_trans, note_out_trans;
    logic       note_en_out_trans, write_note_trans, transposer_busy;
    transposer transposer0 (
        .clk, .reset, .start(transpose_start), .up(transpose_up),
        .note_in(note_out_trans), .step_num(step_num_trans),
        .note_out(note_in_trans), .write_note(write_note_trans), .busy(transposer_busy)
    );

    // connect step sequencer and transposer to memory -----------------------------------------------------------------
    step_memory step_memory0 (
        .clk,
        // sequencer side
        .step_num_seq,
        .note_in_seq,
        .note_en_in_seq(note_en_seq_w),
        .write_note_seq,
        .note_out_seq(note_out_seq_w),
        .note_en_out_seq,
        // transposer side
        .step_num_trans,
        .note_in_trans,
        .note_en_in_trans(note_en_out_trans),
        .write_note_trans,
        .note_out_trans,
        .note_en_out_trans
    );

    // audio pathway ---------------------------------------------------------------------------------------------------
    logic gate_open;
    gate gate0 (
        // inputs
        .clk,
        .reset,
        .restart(step_tick | ~playing),
        .length_cycles(GATE_CYCLES),
        // outputs
        .gate_open
    );

    logic               audio_tick, note_on;
    logic signed [23:0] waveform_out;

    assign note_on = note_en_out_seq & playing & gate_open;

    square_wave_generator square_wave_generator0 (
        // inputs
        .clk,
        .reset,
        .audio_tick,
        .note_on,
        .note_value(note_out_seq_w),
        // outputs
        .waveform_out
    );

    audio_driver audio_driver0 (
        .CLOCK_50(clk),
        .reset,
        .dac_left(waveform_out),
        .dac_right(waveform_out),
        .adc_left(),
        .adc_right(),
        .advance(audio_tick),
        .FPGA_I2C_SCLK,
        .FPGA_I2C_SDAT,
        .AUD_XCK,
        .AUD_DACLRCK,
        .AUD_ADCLRCK,
        .AUD_BCLK,
        .AUD_ADCDAT,
        .AUD_DACDAT
    );

    // visual feedback -------------------------------------------------------------------------------------------------
    seg7 #(.ACTIVE_LOW(1)) seg7_step_high (.digit({1'b0, step_num_seq[6:4]}), .leds(HEX5));
    seg7 #(.ACTIVE_LOW(1)) seg7_step_low (.digit(step_num_seq[3:0]), .leds(HEX4));

    midi_to_seg7 midi_to_seg7_current (
        .note(note_out_seq_w),
        .note_en(note_en_out_seq),
        .seg7_high(HEX1),
        .seg7_low(HEX0)
    );

    logic [6:0] note_pending_high, note_pending_low;
    midi_to_seg7 midi_to_seg7_pending (
        .note(note_in),
        .note_en(1'b1),
        .seg7_high(note_pending_high),
        .seg7_low(note_pending_low)
    );

    // light up HEX3 and HEX2 only in edit mode
    always_comb begin
        if (mode) begin
            HEX3 = note_pending_high;
            HEX2 = note_pending_low;
        end else begin
            HEX3 = 7'b1111111;   // blank
            HEX2 = 7'b1111111;
        end
    end
endmodule



// System-level, self-checking testbench for the requirements (numbers in the messages).
// Simulate with tb/audio_driver_stub.sv in place of the audio_driver folder, the altera_mf
// library (altsyncram) and ram128x8.mif in the simulation directory, and -voptargs=+acc.
// Shortened timing: one step = TICK + 1 = 300 clocks, gate = 225 clocks (75%).
// Where we changed a requirement on purpose, the check follows the design:
//   - 128 steps instead of 64 (17, 28)
//   - reset does not clear or reload the sequence (27)
//   - HEX3-2 show the note input in edit mode only (12)
module DE1_SoC_tb();
    timeunit 1ns; timeprecision 1ps;   // the RAM simulation model has its own timescale
    localparam CLOCK_PERIOD = 20;      // 50 MHz
    localparam logic [23:0] TICK = 24'd299, GATE = 24'd225;
    localparam int KEY_PLAY = 0, KEY_WRITE = 0, KEY_NEXT = 1, KEY_PREV = 2, KEY_DELETE = 3;
    localparam logic [6:0] BLANK = 7'b1111111, UNDERSCORE = 7'b1110111;
    localparam logic signed [23:0] AMP = 24'sh10_0000;

    logic       CLOCK_50;
    logic [3:0] KEY;
    logic [9:0] SW;
    logic [9:0] LEDR;
    logic [6:0] HEX0, HEX1, HEX2, HEX3, HEX4, HEX5;
    logic       FPGA_I2C_SCLK, AUD_XCK, AUD_DACDAT;
    wire        FPGA_I2C_SDAT, AUD_DACLRCK, AUD_ADCLRCK, AUD_BCLK;

    DE1_SoC #(.TICK_CYCLES(TICK), .GATE_CYCLES(GATE)) dut (
        .CLOCK_50, .KEY, .SW, .LEDR, .HEX0, .HEX1, .HEX2, .HEX3, .HEX4, .HEX5,
        .FPGA_I2C_SCLK, .FPGA_I2C_SDAT, .AUD_XCK, .AUD_DACLRCK, .AUD_ADCLRCK,
        .AUD_BCLK, .AUD_ADCDAT(1'b0), .AUD_DACDAT);
    defparam dut.audio_driver0.ADV_PERIOD = 10;

    // second copy with the real timing parameters, never clocked: only its parameters are checked
    DE1_SoC dut_default (
        .CLOCK_50(1'b0), .KEY(4'hF), .SW(10'b0), .LEDR(), .HEX0(), .HEX1(), .HEX2(), .HEX3(),
        .HEX4(), .HEX5(), .FPGA_I2C_SCLK(), .FPGA_I2C_SDAT(), .AUD_XCK(), .AUD_DACLRCK(),
        .AUD_ADCLRCK(), .AUD_BCLK(), .AUD_ADCDAT(1'b0), .AUD_DACDAT());

    initial begin
        CLOCK_50 <= 0;
        forever #(CLOCK_PERIOD / 2) CLOCK_50 <= ~CLOCK_50;
    end

    // ---------------- helpers ----------------
    task press(input int k);
        KEY[k] <= 0; repeat (6) @(posedge CLOCK_50);
        KEY[k] <= 1; repeat (6) @(posedge CLOCK_50);
    endtask

    task set_mode(input logic m);
        SW[9] <= m; repeat (6) @(posedge CLOCK_50);
    endtask

    function automatic logic [7:0] mem(input int i);
        return dut.step_memory0.u_ram.altsyncram_component.m_default.altsyncram_inst.mem_data[i];
    endfunction

    // note and note/rest bit of a step (Quartus does not allow mem(i)[6:0])
    function automatic logic [6:0] note_at(input int i);
        logic [7:0] v;
        v = mem(i);
        return v[6:0];
    endfunction
    function automatic logic en_at(input int i);
        logic [7:0] v;
        v = mem(i);
        return v[7];
    endfunction

    function automatic logic [6:0] step();
        return dut.step_num_seq;
    endfunction

    // expected active-low 7-segment pattern for a hex digit
    function automatic logic [6:0] hex(input logic [3:0] d);
        case (d)
            4'h0: return 7'b1000000;  4'h1: return 7'b1111001;  4'h2: return 7'b0100100;  4'h3: return 7'b0110000;
            4'h4: return 7'b0011001;  4'h5: return 7'b0010010;  4'h6: return 7'b0000010;  4'h7: return 7'b1111000;
            4'h8: return 7'b0000000;  4'h9: return 7'b0010000;  4'hA: return 7'b0001000;  4'hB: return 7'b0000011;
            4'hC: return 7'b1000110;  4'hD: return 7'b0100001;  4'hE: return 7'b0000110;  default: return 7'b0001110;
        endcase
    endfunction

    // expected step after a transpose: note +/-1 clamped to 0..127, note/rest bit unchanged
    function automatic logic [7:0] t_up(input logic [7:0] v);
        return {v[7], (v[6:0] == 7'd127) ? 7'd127 : v[6:0] + 7'd1};
    endfunction
    function automatic logic [7:0] t_down(input logic [7:0] v);
        return {v[7], (v[6:0] == 7'd0) ? 7'd0 : v[6:0] - 7'd1};
    endfunction

    // ---------------- monitors (checked at the end) ----------------
    int bad_level = 0, sound_not_playing = 0, sound_on_rest = 0, channel_mismatch = 0;
    int write_while_busy = 0, step_jumps = 0;
    logic [6:0] last_step;

    always @(negedge CLOCK_50) begin
        // 36: only 0 or +/-2^20, the same on both channels
        if (!(dut.waveform_out == 0 || dut.waveform_out == AMP || dut.waveform_out == -AMP)) bad_level++;
        if (dut.audio_driver0.dac_left !== dut.waveform_out || dut.audio_driver0.dac_right !== dut.waveform_out) channel_mismatch++;
        // 16: sound only while playing; 30: never on a rest
        if (dut.waveform_out != 0 && !dut.playing) sound_not_playing++;
        if (dut.waveform_out != 0 && !dut.note_en_out_seq) sound_on_rest++;
        // 21: the sequencer never writes while the transposer is busy
        if (dut.step_memory0.u_ram.wren_a === 1'b1 && dut.transposer_busy === 1'b1) write_while_busy++;
    end

    // while playing, the step only ever moves forward by one (also during a transpose)
    always @(posedge CLOCK_50) begin
        if (dut.playing === 1'b1 && dut.step_num_seq !== last_step && dut.step_num_seq !== last_step + 7'd1) step_jumps++;
        last_step <= dut.step_num_seq;
    end

    // ---------------- test sequence ----------------
    logic [7:0] snap [128];
    int         len [4], open [4];
    int         bad, cyc, s, held;

    initial begin
        KEY <= 4'hF; SW <= 10'b0;

        // ---- 1, 27: reset -> step 0, paused; the sequence is kept (decided) ----
        repeat (4) @(posedge CLOCK_50);
        for (int i = 0; i < 128; i++) snap[i] = mem(i);
        SW[8] <= 1; repeat (6) @(posedge CLOCK_50); SW[8] <= 0; repeat (6) @(posedge CLOCK_50);
        assert(step() == 0 && !dut.playing) else $error("1/27: after reset Expected step 0 paused, Got step %0d playing %0d", step(), dut.playing);
        assert(HEX5 == hex(0) && HEX4 == hex(0)) else $error("11: HEX5-4 do not show 00 after reset");
        bad = 0; for (int i = 0; i < 128; i++) if (mem(i) !== snap[i]) bad++;
        assert(bad == 0) else $error("27 (decided): reset changed %0d steps of the sequence", bad);

        // ---- 26: real timing parameters ----
        assert(dut_default.TICK_CYCLES + 1 == 7_500_000) else $error("26: step period is not 150 ms (400 steps/min) at 50 MHz");
        assert(dut_default.GATE_CYCLES * 4 == (dut_default.TICK_CYCLES + 1) * 3) else $error("29: gate length is not 75%% of the step");

        // ---- 2, 12, 37: play mode ----
        assert(dut.mode == 0) else $error("2: mode is not play with SW[9]=0");
        assert(LEDR[0] === 1'b0) else $error("37: LEDR[0] should be off in play mode, Got: %b", LEDR[0]);
        assert(HEX3 == BLANK && HEX2 == BLANK) else $error("12 (decided): HEX3-2 should be blank in play mode");

        // ---- 2, 3, 12, 37: edit mode and note input ----
        set_mode(1);
        assert(dut.mode == 1) else $error("2: mode is not edit with SW[9]=1");
        assert(LEDR[0] === 1'b1) else $error("37: LEDR[0] should be on in edit mode, Got: %b", LEDR[0]);
        SW[6:0] <= 7'h3C; repeat (6) @(posedge CLOCK_50);
        assert(HEX3 == hex(4'h3) && HEX2 == hex(4'hC)) else $error("3/12: HEX3-2 do not show note input 3C");

        // ---- 7, 13, 18, 19: write a note ----
        press(KEY_WRITE);
        assert(mem(0) == {1'b1, 7'h3C}) else $error("7/18/19: step 0 Expected {1,3C}, Got %h", mem(0));
        assert(HEX1 == hex(4'h3) && HEX0 == hex(4'hC)) else $error("13: HEX1-0 do not show stored note 3C");

        // ---- 9, 11: next step ----
        press(KEY_NEXT);
        assert(step() == 1) else $error("9: next: Expected step 1, Got: %0d", step());
        assert(HEX5 == hex(0) && HEX4 == hex(1)) else $error("11: HEX5-4 do not show 01");
        SW[6:0] <= 7'h45; repeat (6) @(posedge CLOCK_50);
        press(KEY_WRITE);
        assert(mem(1) == {1'b1, 7'h45}) else $error("7: step 1 Expected {1,45}, Got %h", mem(1));

        // ---- 8, 14: mark as rest ----
        press(KEY_DELETE);
        assert(en_at(1) == 0) else $error("8: delete did not mark step 1 as a rest, Got %h", mem(1));
        assert(HEX1 == UNDERSCORE && HEX0 == UNDERSCORE) else $error("14: rest is not shown as __ on HEX1-0");

        // ---- 10: previous step ----
        press(KEY_PREV);
        assert(step() == 0) else $error("10: prev: Expected step 0, Got: %0d", step());
        assert(HEX1 == hex(4'h3) && HEX0 == hex(4'hC)) else $error("13: HEX1-0 do not show 3C at step 0");

        // ---- 28, 11: wrap 0 <-> 127 (128 steps, decided) ----
        press(KEY_PREV);
        assert(step() == 127) else $error("28: prev from 0: Expected 127, Got: %0d", step());
        assert(HEX5 == hex(4'h7) && HEX4 == hex(4'hF)) else $error("11: HEX5-4 do not show 7F");
        press(KEY_NEXT);
        assert(step() == 0) else $error("28: next from 127: Expected 0, Got: %0d", step());

        // ---- 34: a key held for a long time moves exactly one step ----
        KEY[KEY_NEXT] <= 0; repeat (200) @(posedge CLOCK_50); KEY[KEY_NEXT] <= 1; repeat (6) @(posedge CLOCK_50);
        assert(step() == 1) else $error("34: long press: Expected step 1, Got: %0d", step());
        press(KEY_PREV);

        // ---- set up steps 0-3: note 69, rest, note 60, note 72 ----
        SW[6:0] <= 7'd69; repeat (6) @(posedge CLOCK_50); press(KEY_WRITE); press(KEY_NEXT);
        press(KEY_DELETE); press(KEY_NEXT);
        SW[6:0] <= 7'd60; repeat (6) @(posedge CLOCK_50); press(KEY_WRITE); press(KEY_NEXT);
        SW[6:0] <= 7'd72; repeat (6) @(posedge CLOCK_50); press(KEY_WRITE);
        press(KEY_PREV); press(KEY_PREV); press(KEY_PREV);
        assert(step() == 0) else $error("setup: Expected step 0, Got: %0d", step());

        // ---- 24: edit -> play mode enters the paused state ----
        set_mode(0);
        assert(!dut.playing && step() == 0) else $error("24: leaving edit mode should pause at step 0");

        // ---- 4, 26, 29, 30, 31, 35: play steps 0-3 ----
        KEY[KEY_PLAY] <= 0;
        @(posedge dut.playing);
        for (int i = 0; i < 4; i++) begin len[i] = 0; open[i] = 0; end
        cyc = 0;
        while (step() < 4 && cyc < 2000) begin
            @(negedge CLOCK_50);
            cyc++;
            if (cyc == 6) KEY[KEY_PLAY] <= 1;
            s = step();
            if (s < 4) begin
                len[s]++;
                if (dut.note_on) open[s]++;
                // 35: the square wave plays the stored note (the RAM output lags a step change by one clock)
                if (len[s] > 1 && dut.note_on)
                    assert(dut.note_out_seq_w == note_at(s)) else $error("35: step %0d plays note %0d, stored %0d", s, dut.note_out_seq_w, note_at(s));
            end
        end
        $display("steps 0-3: length %0d %0d %0d %0d clocks, note on %0d %0d %0d %0d clocks",
                 len[0], len[1], len[2], len[3], open[0], open[1], open[2], open[3]);
        assert(dut.playing) else $error("4: KEY0 did not start playback");
        assert(len[1] == TICK + 1 && len[2] == TICK + 1) else $error("26: step length Expected %0d clocks, Got %0d and %0d", TICK + 1, len[1], len[2]);
        assert(open[0] == GATE) else $error("31: first step after play: Expected full %0d note clocks, Got: %0d", GATE, open[0]);
        // the RAM output lags a step change by one clock, so the previous note can run 1 clock (20 ns) into the next step
        assert(open[1] <= 1) else $error("30: rest step sounded for %0d clocks", open[1]);
        assert(open[2] >= GATE - 1 && open[2] <= GATE) else $error("29: note step: Expected %0d note clocks (75%%), Got: %0d", GATE, open[2]);

        // ---- 4, 22, 23: pause holds the step, play resumes from it ----
        press(KEY_PLAY);
        held = step();
        assert(!dut.playing) else $error("4: KEY0 did not pause");
        repeat (1000) @(posedge CLOCK_50);
        assert(step() == held) else $error("22: paused: step moved from %0d to %0d", held, step());
        press(KEY_PLAY);
        assert(dut.playing) else $error("4/23: KEY0 did not resume");
        @(dut.step_num_seq); #1;
        assert(step() == 7'(held + 1)) else $error("23: resume: Expected next step %0d, Got: %0d", held + 1, step());

        // ---- 22, 24, 25: play -> edit holds the step; edit -> play mode is paused there ----
        held = step();
        set_mode(1);
        assert(!dut.playing && step() == held) else $error("22: edit mode: Expected step %0d held, Got: %0d", held, step());
        repeat (1000) @(posedge CLOCK_50);
        assert(step() == held) else $error("22: edit mode: step moved");
        set_mode(0);
        repeat (1000) @(posedge CLOCK_50);
        assert(!dut.playing && step() == held) else $error("24/25: back in play mode: Expected paused at step %0d, Got step %0d playing %0d", held, step(), dut.playing);

        // ---- 28: playback wraps 127 -> 0 ----
        set_mode(1);
        while (step() != 127) press(KEY_PREV);
        set_mode(0);
        press(KEY_PLAY);
        cyc = 0; while (step() != 0 && cyc < 1000) begin @(posedge CLOCK_50); cyc++; end
        assert(step() == 0) else $error("28: playback did not wrap from 127 to 0");
        press(KEY_PLAY);

        // ---- 5, 6, 32: transpose up and down while paused; clamping at both ends ----
        set_mode(1);
        while (step() != 0) press(KEY_PREV);
        SW[6:0] <= 7'd127; repeat (6) @(posedge CLOCK_50); press(KEY_WRITE); press(KEY_NEXT);
        SW[6:0] <= 7'd0;   repeat (6) @(posedge CLOCK_50); press(KEY_WRITE); press(KEY_DELETE);   // rest with note 0
        set_mode(0);
        for (int i = 0; i < 128; i++) snap[i] = mem(i);
        press(KEY_NEXT);
        repeat (300) @(posedge CLOCK_50);
        bad = 0; for (int i = 0; i < 128; i++) if (mem(i) !== t_up(snap[i])) bad++;
        assert(bad == 0) else $error("5/32: transpose up: %0d of 128 steps wrong", bad);
        assert(mem(0) == {1'b1, 7'd127}) else $error("32: note 127 should stay 127 going up, Got %h", mem(0));
        press(KEY_PREV);
        repeat (300) @(posedge CLOCK_50);
        bad = 0; for (int i = 0; i < 128; i++) if (mem(i) !== t_down(t_up(snap[i]))) bad++;
        assert(bad == 0) else $error("6/32: transpose down: %0d of 128 steps wrong", bad);
        press(KEY_PREV);
        repeat (300) @(posedge CLOCK_50);
        assert(mem(1) == {1'b0, 7'd0}) else $error("32: rest with note 0 should stay {0,0} going down, Got %h", mem(1));
        press(KEY_NEXT);                         // undo the last transpose
        repeat (300) @(posedge CLOCK_50);

        // ---- 20, 33: transpose while playing; playback keeps stepping normally ----
        press(KEY_PLAY);
        assert(dut.playing) else $error("33: could not start playback");
        for (int i = 0; i < 128; i++) snap[i] = mem(i);
        held = step();
        press(KEY_NEXT);
        repeat (300) @(posedge CLOCK_50);
        bad = 0; for (int i = 0; i < 128; i++) if (mem(i) !== t_up(snap[i])) bad++;
        assert(bad == 0) else $error("33: transpose while playing: %0d of 128 steps wrong", bad);
        assert(dut.playing) else $error("33: transposing stopped playback");
        repeat (700) @(posedge CLOCK_50);
        assert(step() != held) else $error("20/33: playback stopped stepping during a transpose");
        press(KEY_PLAY);

        // ---- 21: try to write a note while the transposer is busy ----
        press(KEY_NEXT);                         // transpose starts (256 clocks)
        set_mode(1);
        press(KEY_WRITE);                        // must not reach the RAM while busy
        repeat (300) @(posedge CLOCK_50);
        set_mode(0);

        // ---- 1, 27: reset while playing at a nonzero step ----
        press(KEY_PLAY);
        repeat (700) @(posedge CLOCK_50);
        for (int i = 0; i < 128; i++) snap[i] = mem(i);
        SW[8] <= 1; repeat (6) @(posedge CLOCK_50); SW[8] <= 0; repeat (6) @(posedge CLOCK_50);
        assert(step() == 0 && !dut.playing) else $error("1/27: reset while playing: Expected step 0 paused, Got step %0d playing %0d", step(), dut.playing);
        bad = 0; for (int i = 0; i < 128; i++) if (mem(i) !== snap[i]) bad++;
        assert(bad == 0) else $error("27 (decided): reset changed %0d steps of the sequence", bad);

        // ---- monitor results ----
        assert(bad_level == 0) else $error("36: %0d samples were not 0 or +/-2^20", bad_level);
        assert(channel_mismatch == 0) else $error("36: left/right channels differed from the waveform in %0d samples", channel_mismatch);
        assert(sound_not_playing == 0) else $error("16: sound while not playing in %0d clocks", sound_not_playing);
        assert(sound_on_rest == 0) else $error("30: sound on a rest step in %0d clocks", sound_on_rest);
        assert(step_jumps == 0) else $error("20/33: step jumped by more than one while playing (%0d times)", step_jumps);
        assert(write_while_busy == 0) else $error("21: the sequencer wrote to the RAM while the transposer was busy (%0d clocks)", write_while_busy);

        $display("DE1_SoC_tb finished");
        $stop;
    end
endmodule
