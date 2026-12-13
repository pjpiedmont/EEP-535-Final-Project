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



// Requirements 29, 31: after each restart (step tick, or the start of playback) the gate is open
// for exactly length_cycles clocks, then closed until the next restart.
module gate_tb();
    localparam CLOCK_PERIOD = 100;

    logic        clk, reset, restart, gate_open;
    logic [23:0] length_cycles;

    gate dut (.clk, .reset, .restart, .length_cycles, .gate_open);

    initial begin
        clk <= 0;
        forever #(CLOCK_PERIOD / 2) clk <= ~clk;
    end

    initial begin
        length_cycles <= 24'd6; restart <= 0;
        reset <= 1; @(posedge clk); reset <= 0; #1;
        assert(gate_open) else $error("gate should be open (count 0) after reset");

        // open for exactly 6 clocks after a restart, then closed
        restart <= 1; @(posedge clk); restart <= 0;
        for (int i = 0; i < 20; i++) begin
            #1 assert(gate_open == (i < 6)) else $error("%0d clocks after restart: Expected gate_open=%0d, Got: %0d", i, i < 6, gate_open);
            @(posedge clk);
        end

        // a restart while open starts a full new length
        restart <= 1; @(posedge clk); restart <= 0;
        repeat (3) @(posedge clk);
        restart <= 1; @(posedge clk); restart <= 0;
        for (int i = 0; i < 10; i++) begin
            #1 assert(gate_open == (i < 6)) else $error("retrigger, %0d clocks: Expected gate_open=%0d, Got: %0d", i, i < 6, gate_open);
            @(posedge clk);
        end

        // restart held high (playback stopped) keeps the gate ready at count 0
        restart <= 1; repeat (20) @(posedge clk); #1;
        assert(gate_open) else $error("gate closed while restart was held");
        restart <= 0;

        // reset reopens a closed gate
        repeat (10) @(posedge clk); #1;
        assert(!gate_open) else $error("gate did not close");
        reset <= 1; @(posedge clk); reset <= 0; #1;
        assert(gate_open) else $error("reset did not reopen the gate");

        $stop;
    end
endmodule
