module step_tick_generator (
    input  logic        clk,
    input  logic        reset,
    input  logic [23:0] tick_cycles,
    input  logic        playing,
    output logic        step_tick
);
    typedef enum logic { S_IDLE, S_COUNT } state_t;
    state_t ps, ns;

    logic [23:0] count;
    logic        incr, clr;

    // DFFs
    always_ff @(posedge clk) begin
        if (reset) ps <= S_IDLE;
        else       ps <= ns;
    end

    // next state logic
    always_comb begin
        ns = ps;  // default

        case (ps)
            S_IDLE:  if (playing)  ns = S_COUNT;
            S_COUNT: if (~playing) ns = S_IDLE;
        endcase
    end

    // Moore output logic
    assign incr = (ps == S_COUNT);
    assign clr  = (ps == S_IDLE) | step_tick;  // reset counter after tick


    // datapath
    always_ff @(posedge clk) begin
        if (reset | clr) count <= 24'd0;
        else if (incr)   count <= count + 24'd1;
    end

    assign step_tick = playing & (count == tick_cycles);
endmodule



// Requirements 26, 39: one-cycle step_tick enables, one every tick_cycles + 1 clocks while playing;
// none while not playing; restarting playback starts a fresh count.
module step_tick_generator_tb();
    localparam CLOCK_PERIOD = 100;

    logic        clk, reset, playing, step_tick;
    logic [23:0] tick_cycles;
    int          cycles, ticks;

    step_tick_generator dut (.clk, .reset, .tick_cycles, .playing, .step_tick);

    initial begin
        clk <= 0;
        forever #(CLOCK_PERIOD / 2) clk <= ~clk;
    end

    always @(posedge clk) if (step_tick === 1'b1) ticks++;

    initial begin
        tick_cycles <= 24'd9; playing <= 0;
        reset <= 1; @(posedge clk); reset <= 0;

        // no ticks while not playing
        ticks = 0; repeat (30) @(posedge clk);
        assert(ticks == 0) else $error("step_tick while not playing (%0d ticks)", ticks);

        // first tick tick_cycles + 1 clocks after playing goes high
        playing <= 1;
        cycles = 0; do begin @(posedge clk); #1; cycles++; end while (!step_tick && cycles < 100);
        assert(cycles == 10) else $error("first tick: Expected after 10 clocks, Got: %0d", cycles);

        // one-cycle pulse, then one every tick_cycles + 1 clocks
        for (int t = 0; t < 3; t++) begin
            @(posedge clk); #1;
            assert(!step_tick) else $error("step_tick is longer than one cycle");
            cycles = 1; do begin @(posedge clk); #1; cycles++; end while (!step_tick && cycles < 100);
            assert(cycles == 10) else $error("tick period: Expected 10 clocks, Got: %0d", cycles);
        end

        // stop in the middle of a count: no ticks while stopped
        repeat (4) @(posedge clk);
        playing <= 0;
        ticks = 0; repeat (30) @(posedge clk);
        assert(ticks == 0) else $error("step_tick after playback stopped (%0d ticks)", ticks);

        // restart: a fresh count, not the leftover one
        playing <= 1;
        cycles = 0; do begin @(posedge clk); #1; cycles++; end while (!step_tick && cycles < 100);
        assert(cycles == 10) else $error("restart: Expected first tick after 10 clocks, Got: %0d", cycles);

        // the tick is gated by playing in the same cycle
        playing <= 0; #1;
        assert(!step_tick) else $error("step_tick stayed high after playing went low");

        // reset in the middle of a count restarts it
        playing <= 1; repeat (5) @(posedge clk);
        reset <= 1; @(posedge clk); reset <= 0; #1;
        cycles = 0; do begin @(posedge clk); #1; cycles++; end while (!step_tick && cycles < 100);
        assert(cycles == 10) else $error("after reset: Expected first tick after 10 clocks, Got: %0d", cycles);

        $stop;
    end
endmodule
