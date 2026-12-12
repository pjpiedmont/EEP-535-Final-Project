// 24-bit phase accumulator stepped once per audio_tick (48 kHz). The MSB gives a square
// wave swinging between +/-0x10_0000 (about -18 dBFS); output is 0 when note_on = 0.
module square_wave_generator (
    input  logic               clk,
    input  logic               reset,
    input  logic               audio_tick,
    input  logic               note_on,
    input  logic [6:0]         note_value,
    output logic signed [23:0] audio_out
);
    localparam logic signed [23:0] POS =  24'sh10_0000;
    localparam logic signed [23:0] NEG = -24'sh10_0000;      // 24'hF0_0000

    logic [23:0] tuning_word, phase;

    tuning_word_lookup u_rom (.note(note_value), .tuning_word);

    always_ff @(posedge clk) begin
        if (reset)           phase <= 24'd0;
        else if (audio_tick) phase <= phase + tuning_word;
    end

    assign audio_out = note_on ? (phase[23] ? POS : NEG) : 24'sd0;
endmodule
