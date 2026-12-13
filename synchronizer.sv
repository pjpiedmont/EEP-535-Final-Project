module synchronizer #(
    parameter WIDTH = 1
) (
    input  logic             clk,
    input  logic [WIDTH-1:0] in_async,
    output logic [WIDTH-1:0] out_sync
);
    logic [WIDTH-1:0] metastable;

    always_ff @(posedge clk) begin
        metastable <= in_async;
        out_sync   <= metastable;
    end
endmodule
