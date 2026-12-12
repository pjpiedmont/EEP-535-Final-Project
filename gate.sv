// gate_open stays high for the first gate_cycles clocks after each restart pulse, then the
// counter holds (count + gate_open, as in the diagram: the inverted comparator output is the
// adder's increment, so it adds 0 once count == gate_cycles).
// One deviation from the drawing: restart = step_tick | ~playing (drawing: step_tick only), so the
// counter is not left saturated while paused and the first step after play still gets a gate.
module gate (
    input  logic        clk,
    input  logic        reset,
    input  logic        restart,
    input  logic [23:0] gate_cycles,
    output logic        gate_open
);
    logic [23:0] count;

    assign gate_open = (count != gate_cycles);

    always_ff @(posedge clk) begin
        if (reset | restart) count <= 24'd0;
        else if (gate_open)  count <= count + 24'd1;
    end
endmodule
