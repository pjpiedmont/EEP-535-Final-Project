module gate (
    input  logic        clk,
    input  logic        reset,
    input  logic        restart,
    input  logic [23:0] length_cycles,
    output logic        gate_open
);
    logic [23:0] count;

    assign gate_open = (count != length_cycles);

    always_ff @(posedge clk) begin
        if (reset | restart) count <= 24'd0;
        else if (gate_open)  count <= count + 24'd1;
    end
endmodule
