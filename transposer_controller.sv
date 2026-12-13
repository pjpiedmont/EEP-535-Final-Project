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
