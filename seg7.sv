// Hex digit -> active-low 7-segment pattern, leds[6:0] = {g,f,e,d,c,b,a}.
module seg7 (
    input  logic [3:0] hex,
    output logic [6:0] leds
);
    always_comb begin
        case (hex)
            4'h0: leds = 7'b100_0000;
            4'h1: leds = 7'b111_1001;
            4'h2: leds = 7'b010_0100;
            4'h3: leds = 7'b011_0000;
            4'h4: leds = 7'b001_1001;
            4'h5: leds = 7'b001_0010;
            4'h6: leds = 7'b000_0010;
            4'h7: leds = 7'b111_1000;
            4'h8: leds = 7'b000_0000;
            4'h9: leds = 7'b001_0000;
            4'hA: leds = 7'b000_1000;
            4'hB: leds = 7'b000_0011;
            4'hC: leds = 7'b100_0110;
            4'hD: leds = 7'b010_0001;
            4'hE: leds = 7'b000_0110;
            4'hF: leds = 7'b000_1110;
        endcase
    end
endmodule
