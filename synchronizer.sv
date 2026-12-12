// Two-flip-flop synchronizer for asynchronous inputs (KEY, SW).
module synchronizer #(parameter WIDTH = 1) (
    input  logic             clk,
    input  logic [WIDTH-1:0] in_async,
    output logic [WIDTH-1:0] out_sync
);
    logic [WIDTH-1:0] meta;
    always_ff @(posedge clk) begin
        meta     <= in_async;
        out_sync <= meta;
    end
endmodule
