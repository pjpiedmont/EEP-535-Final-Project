// Shows a 7-bit MIDI note as two hex digits; "_" in both digits when note_en = 0 (rest).
module midi_to_seg7 (
    input  logic [6:0] note,
    input  logic       note_en,
    output logic [6:0] seg7_high,
    output logic [6:0] seg7_low
);
    localparam logic [6:0] UNDERSCORE = 7'b111_0111;   // only segment d lit
    logic [6:0] high_leds, low_leds;

    seg7 u_high (.hex({1'b0, note[6:4]}), .leds(high_leds));
    seg7 u_low  (.hex(note[3:0]),         .leds(low_leds));

    assign seg7_high = note_en ? high_leds : UNDERSCORE;
    assign seg7_low  = note_en ? low_leds  : UNDERSCORE;
endmodule
