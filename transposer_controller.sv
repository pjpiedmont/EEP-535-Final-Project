module transposer_controller (
    input  logic clk,
    input  logic reset,
    input  logic start,
    input  logic overflow,
    output logic incr_step,
    output logic write_note,
    output logic load_direction,
    output logic clr_counter,
    output logic busy
);
    typedef enum logic [1:0] { S_IDLE, S_READ, S_WRITE } state_t;
    state_t ps, ns;

    // DFFs
    always_ff @(posedge clk) begin
        if (reset) ps <= S_IDLE;
        else       ps <= ns;
    end

    // next state logic
    always_comb begin
        ns = ps;  // stay in current state by default

        case (ps)
            S_IDLE: if (start) ns = S_READ;

            S_READ: ns = S_WRITE;

            S_WRITE: begin
                if (overflow) ns = S_IDLE;
                else          ns = S_READ;
            end

            default: ns = S_IDLE;
        endcase
    end

    // Mealy output logic
    always_comb begin
        // defaults
        clr_counter = 1'b0;
        load_direction = 1'b0;

        if (ps == S_IDLE && start) begin
            clr_counter = 1'b1;
            load_direction = 1'b1;
        end
    end

    // Moore output logic
    assign busy       = (ps != S_IDLE);
    assign incr_step  = (ps == S_WRITE);
    assign write_note = (ps == S_WRITE);
endmodule



// S_IDLE -> (start) S_READ <-> S_WRITE -> (overflow) S_IDLE. A full pass is 128 read/write
// pairs = 256 busy cycles; start is ignored while busy.
module transposer_controller_tb();
    localparam CLOCK_PERIOD = 100;

    logic clk, reset, start, overflow, incr_step, write_note, load_direction, clr_counter, busy;
    logic use_model, overflow_manual;
    int   steps, busy_cycles, write_cycles;

    transposer_controller dut (.clk, .reset, .start, .overflow, .incr_step, .write_note,
                               .load_direction, .clr_counter, .busy);

    // stand-in for the datapath's step counter during the full-pass test
    always @(posedge clk)
        if (clr_counter) steps <= 0;
        else if (incr_step) steps <= steps + 1;
    assign overflow = use_model ? (steps == 127) : overflow_manual;

    initial begin
        clk <= 0;
        forever #(CLOCK_PERIOD / 2) clk <= ~clk;
    end

    initial begin
        start <= 0; use_model <= 0; overflow_manual <= 0;

        reset <= 1; @(posedge clk); reset <= 0; #1;
        assert(!busy && !incr_step && !write_note && !load_direction && !clr_counter) else $error("idle after reset: all outputs should be 0");

        // start: load_direction and clr_counter in the same cycle (Mealy)
        start <= 1; #1;
        assert(load_direction && clr_counter && !busy) else $error("start in S_IDLE: Expected load_direction and clr_counter");
        @(posedge clk); start <= 0; #1;
        assert(busy && !incr_step && !write_note && !load_direction && !clr_counter) else $error("S_READ: Expected busy only");
        @(posedge clk); #1;
        assert(busy && incr_step && write_note) else $error("S_WRITE: Expected busy, incr_step, write_note");
        @(posedge clk); #1;
        assert(busy && !incr_step && !write_note) else $error("back in S_READ: Expected busy only");

        // start ignored while busy
        start <= 1; #1;
        assert(!load_direction && !clr_counter) else $error("start while busy reloaded the direction/counter");
        @(posedge clk); start <= 0; #1;
        assert(busy && write_note) else $error("start while busy changed the sequence");

        // overflow is ignored in S_READ and ends the pass in S_WRITE
        @(posedge clk); overflow_manual <= 1; #1;              // S_READ
        @(posedge clk); #1;
        assert(busy && write_note) else $error("overflow in S_READ ended the pass early");
        @(posedge clk); overflow_manual <= 0; #1;
        assert(!busy && !incr_step && !write_note) else $error("overflow in S_WRITE did not return to S_IDLE");
        repeat (3) @(posedge clk); #1;
        assert(!busy) else $error("did not stay idle");

        // full pass with a counter: 256 busy cycles, 128 writes, every write also increments
        use_model <= 1;
        start <= 1; @(posedge clk); start <= 0; #1;
        busy_cycles = 0; write_cycles = 0;
        while (busy && busy_cycles < 1000) begin
            busy_cycles++;
            if (write_note) write_cycles++;
            assert(write_note == incr_step) else $error("write_note and incr_step differ");
            @(posedge clk); #1;
        end
        assert(busy_cycles == 256) else $error("full pass: Expected 256 busy cycles, Got: %0d", busy_cycles);
        assert(write_cycles == 128) else $error("full pass: Expected 128 writes, Got: %0d", write_cycles);

        // reset in the middle of a pass -> idle
        start <= 1; @(posedge clk); start <= 0;
        repeat (10) @(posedge clk);
        reset <= 1; @(posedge clk); reset <= 0; #1;
        assert(!busy) else $error("reset did not stop the transposer");

        $stop;
    end
endmodule
