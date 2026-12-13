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
