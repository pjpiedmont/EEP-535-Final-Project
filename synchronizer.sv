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



// Requirement 40: every value reaches out_sync exactly two clock edges after it is applied.
module synchronizer_tb();
    localparam CLOCK_PERIOD = 100;

    logic       clk;
    logic [3:0] in_async, out_sync;

    synchronizer #(.WIDTH(4)) dut (.clk, .in_async, .out_sync);

    initial begin
        clk <= 0;
        forever #(CLOCK_PERIOD / 2) clk <= ~clk;
    end

    initial begin
        in_async <= 4'h0; repeat (3) @(posedge clk);   // fill both stages with 0

        // apply a new value every clock: the output always shows the value applied one clock earlier,
        // so each value takes exactly two edges to get through
        for (int i = 1; i < 16; i++) begin
            in_async <= 4'(i);
            @(posedge clk); #1;
            assert(out_sync == 4'(i - 1)) else $error("Output is not delayed by exactly two clocks. Expected: %0h, Got: %0h", 4'(i - 1), out_sync);
        end

        // hold a value: not visible after one edge, visible after two, then stays
        in_async <= 4'hA;
        @(posedge clk); #1;
        assert(out_sync == 4'hF) else $error("Output changed after only one clock. Expected: F, Got: %0h", out_sync);
        @(posedge clk); #1;
        assert(out_sync == 4'hA) else $error("Output did not change after two clocks. Expected: A, Got: %0h", out_sync);
        repeat (3) @(posedge clk); #1;
        assert(out_sync == 4'hA) else $error("Output did not hold a steady input. Expected: A, Got: %0h", out_sync);

        $stop;
    end
endmodule
