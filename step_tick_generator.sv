// Counts 0..tick_cycles while playing; step_tick is a one-cycle pulse when the count
// reaches tick_cycles. The period is tick_cycles + 1 clocks (7,499,999 -> 7,500,000 = 100 BPM
// sixteenth notes at 50 MHz). The counter is held at 0 while not playing.
module step_tick_generator (
    input  logic        clk,
    input  logic        reset,
    input  logic [23:0] tick_cycles,
    input  logic        playing,
    output logic        step_tick
);
    logic [23:0] count;

    assign step_tick = playing & (count == tick_cycles);

    always_ff @(posedge clk) begin
        if (reset | ~playing | step_tick) count <= 24'd0;
        else                              count <= count + 24'd1;
    end
endmodule
