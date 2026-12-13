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
