// Top level: 128-step MIDI step sequencer with square-wave audio. Single clock: CLOCK_50.
//   SW[9]  mode (1 = edit, 0 = play/pause)      SW[8] reset (reloads SONG_FILE)      SW[6:0] note to write
//   KEY3 write, KEY0 delete / play-pause, KEY1 next / transpose up, KEY2 prev / transpose down
//   HEX5-4 step (00-7F), HEX3-2 note from switches, HEX1-0 stored note ("__" = rest)
module DE1_SoC #(
    parameter logic [23:0] TICK_CYCLES = 24'd7_499_999,   // 100 BPM sixteenth notes
    parameter logic [23:0] GATE_CYCLES = 24'd5_625_000,   // first 75% of each step
    parameter              SONG_FILE   = "song.hex"       // sequence loaded on reset ("" = all rests)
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

    // ---------------- input conditioning ----------------
    logic       reset, mode;
    logic [6:0] note_in;
    logic [3:0] key_sync, key_press, key_pulse;   // active-high press, then one-cycle pulse

    synchronizer #(.WIDTH(1)) u_sync_rst  (.clk, .in_async(SW[8]),   .out_sync(reset));
    synchronizer #(.WIDTH(1)) u_sync_mode (.clk, .in_async(SW[9]),   .out_sync(mode));
    synchronizer #(.WIDTH(7)) u_sync_note (.clk, .in_async(SW[6:0]), .out_sync(note_in));
    synchronizer #(.WIDTH(4)) u_sync_key  (.clk, .in_async(KEY),     .out_sync(key_sync));

    assign key_press = ~key_sync;                 // KEYs are active-low
    genvar g;
    generate
        for (g = 0; g < 4; g++) begin : g_edge
            posedge_detector u_pd (.clk, .reset, .in_level(key_press[g]), .out_pulse(key_pulse[g]));
        end
    endgenerate

    logic next_step, prev_step, write_note_btn, delete_note, play_toggle, transpose_start, transpose_up;
    button_decoder u_dec (
        .mode, .btn3(key_pulse[3]), .btn2(key_pulse[2]), .btn1(key_pulse[1]), .btn0(key_pulse[0]),
        .next_step, .prev_step, .write_note(write_note_btn), .delete_note,
        .play_toggle, .transpose_start, .transpose_up
    );

    // ---------------- sequencing ----------------
    logic       playing, step_tick, gate_open;
    logic [6:0] step_num_seq, step_num_trans;
    logic [6:0] note_out_seq_w, note_in_seq, note_in_trans, note_out_trans;
    logic       note_en_seq_w, write_note_seq, note_en_out_seq, note_en_out_trans, write_note_trans, transposer_busy;

    step_sequencer u_seq (
        .clk, .reset, .step_tick, .mode,
        .next_step, .prev_step, .add_note(write_note_btn), .delete_note, .play_toggle,
        .current_note(note_out_seq_w), .note_in,
        .playing, .step_num(step_num_seq), .note_out(note_in_seq),
        .note_en(note_en_seq_w), .write_note(write_note_seq)
    );

    transposer u_trans (
        .clk, .reset, .start(transpose_start), .up(transpose_up),
        .note_in(note_out_trans), .step_num(step_num_trans),
        .note_out(note_in_trans), .write_note(write_note_trans), .busy(transposer_busy)
    );

    step_memory #(.INIT_FILE(SONG_FILE)) u_mem (
        .clk, .reset, .mode, .transposer_busy,
        .step_num_seq, .note_in_seq, .note_en_in_seq(note_en_seq_w), .write_note_seq,
        .note_out_seq(note_out_seq_w), .note_en_out_seq,
        .step_num_trans, .note_in_trans, .note_en_in_trans(note_en_out_trans), .write_note_trans,
        .note_out_trans, .note_en_out_trans
    );

    step_tick_generator u_tick (.clk, .reset, .tick_cycles(TICK_CYCLES), .playing, .step_tick);
    gate u_gate (.clk, .reset, .restart(step_tick | ~playing), .gate_cycles(GATE_CYCLES), .gate_open);

    // ---------------- audio ----------------
    logic               audio_tick, note_on;
    logic signed [23:0] audio_out;

    assign note_on = note_en_out_seq & playing & gate_open;

    square_wave_generator u_sq (
        .clk, .reset, .audio_tick, .note_on, .note_value(note_out_seq_w), .audio_out
    );

    audio_driver u_audio (
        .CLOCK_50(clk), .reset,
        .dac_left(audio_out), .dac_right(audio_out),
        .adc_left(), .adc_right(), .advance(audio_tick),
        .FPGA_I2C_SCLK, .FPGA_I2C_SDAT, .AUD_XCK,
        .AUD_DACLRCK, .AUD_ADCLRCK, .AUD_BCLK, .AUD_ADCDAT, .AUD_DACDAT
    );

    // ---------------- displays ----------------
    seg7 u_step_hi (.hex({1'b0, step_num_seq[6:4]}), .leds(HEX5));
    seg7 u_step_lo (.hex(step_num_seq[3:0]),         .leds(HEX4));
    midi_to_seg7 u_stored  (.note(note_out_seq_w), .note_en(note_en_out_seq), .seg7_high(HEX1), .seg7_low(HEX0));

    logic [6:0] note_pending_high, note_pending_low;
    midi_to_seg7 u_pending (.note(note_in),        .note_en(1'b1),            .seg7_high(note_pending_high), .seg7_low(note_pending_low));

    always_comb begin
        if (mode) begin
            HEX3 = note_pending_high;
            HEX2 = note_pending_low;
        end else begin
            HEX3 = 7'b1111111;   // blank
            HEX2 = 7'b1111111;   // blank
        end
    end
endmodule
