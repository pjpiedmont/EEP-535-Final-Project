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
    logic [3:0] key_pulse;   // active-high press, then one-cycle pulse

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
