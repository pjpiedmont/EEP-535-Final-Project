// One-cycle pulse on each rising edge of in_level.
// prev resets to 1, so a button already held when reset releases gives no pulse.
module posedge_detector (
    input  logic clk,
    input  logic reset,
    input  logic in_level,
    output logic out_pulse
);
    logic prev;
    always_ff @(posedge clk) begin
        if (reset) prev <= 1'b1;
        else       prev <= in_level;
    end
    assign out_pulse = in_level & ~prev;
endmodule
