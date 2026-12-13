module square_wave_generator (
    input  logic               clk,
    input  logic               reset,
    input  logic               audio_tick,
    input  logic               note_on,
    input  logic         [6:0] note_value,
    output logic signed [23:0] waveform_out
);
    localparam logic signed [23:0] AMP_POS =  24'sh10_0000;
    localparam logic signed [23:0] AMP_NEG = -24'sh10_0000;

    logic [23:0] tuning_word, phase;

    tuning_word_lookup tuning_word_lookup0 (.note(note_value), .tuning_word);

    always_ff @(posedge clk) begin
        if (reset)           phase <= 24'd0;
        else if (audio_tick) phase <= phase + tuning_word;
    end

    always_comb begin
        if (note_on) begin
            if (phase[23]) waveform_out = AMP_POS;
            else           waveform_out = AMP_NEG;
        end else begin
            waveform_out = 24'sd0;
        end
    end
endmodule



// Requirements 35, 36: with one audio_tick per 48 kHz sample, the square wave's frequency is
// 440 * 2^((n-69)/12) Hz (within 1 Hz over one second); output is +/-2^20 (-18 dBFS) when on,
// 0 when off; the phase advances only on audio_tick.
module square_wave_generator_tb();
    localparam CLOCK_PERIOD = 100;
    localparam logic signed [23:0] AMP = 24'sh10_0000;   // 2^20 / 2^23 = 1/8 = -18.06 dBFS

    logic               clk, reset, audio_tick, note_on;
    logic         [6:0] note_value;
    logic signed [23:0] waveform_out, last;
    logic        [23:0] phase_before;
    int                 periods, bad_level;
    real                f;

    square_wave_generator dut (.clk, .reset, .audio_tick, .note_on, .note_value, .waveform_out);

    initial begin
        clk <= 0;
        forever #(CLOCK_PERIOD / 2) clk <= ~clk;
    end

    // one second at 48 kHz: an audio tick every clock for 48000 clocks; count rising edges
    task automatic measure(input logic [6:0] n);
        note_value <= n; note_on <= 1; audio_tick <= 1;
        reset <= 1; @(posedge clk); reset <= 0;
        @(posedge clk); #1 last = waveform_out;
        periods = 0; bad_level = 0;
        repeat (48000) begin
            @(posedge clk); #1;
            if (waveform_out != AMP && waveform_out != -AMP) bad_level++;
            if (last == -AMP && waveform_out == AMP) periods++;
            last = waveform_out;
        end
        audio_tick <= 0;
        f = 440.0 * 2.0 ** (($itor(n) - 69.0) / 12.0);
        assert(periods >= f - 1.0 && periods <= f + 1.0) else $error("note %0d: Expected %0.2f Hz, Got: %0d periods in 48000 samples", n, f, periods);
        assert(bad_level == 0) else $error("note %0d: %0d samples were not +/-2^20", n, bad_level);
    endtask

    initial begin
        audio_tick <= 0; note_on <= 0; note_value <= 7'd69;
        reset <= 1; @(posedge clk); reset <= 0;

        // the amplitude is 2^20 in both directions (-18 dBFS)
        assert(dut.AMP_POS == AMP && dut.AMP_NEG == -AMP) else $error("amplitude is not +/-2^20 (-18 dBFS)");

        // silent when note_on = 0, even with audio ticks
        audio_tick <= 1;
        for (int i = 0; i < 100; i++) begin
            @(posedge clk); #1;
            assert(waveform_out == 0) else $error("note_on=0: Expected 0, Got: %0d", waveform_out);
        end

        // the phase advances only on audio_tick
        note_on <= 1; audio_tick <= 0; @(posedge clk); #1;
        phase_before = dut.phase;
        repeat (50) @(posedge clk); #1;
        assert(dut.phase == phase_before) else $error("phase changed without audio_tick");
        audio_tick <= 1; @(posedge clk); #1;
        assert(dut.phase == phase_before + dut.tuning_word) else $error("phase did not advance by the tuning word on audio_tick");

        // equal-tempered frequencies, lowest to highest
        measure(7'd0);     //     8.18 Hz
        measure(7'd21);    //    27.50 Hz (A0)
        measure(7'd60);    //   261.63 Hz (C4)
        measure(7'd69);    //   440.00 Hz (A4)
        measure(7'd70);    //   466.16 Hz
        measure(7'd108);   //  4186.01 Hz (C8)
        measure(7'd127);   // 12543.85 Hz

        $stop;
    end
endmodule
