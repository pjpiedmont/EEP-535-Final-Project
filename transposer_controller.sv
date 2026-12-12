// S_IDLE -> S_TPOSE -> S_DONE -> S_IDLE.
// start (in S_IDLE): load_direction + clr_counter, go to S_TPOSE.
// S_TPOSE: transpose (write one step per clock) and busy until overflow (last step).
module transposer_controller (
    input  logic clk,
    input  logic reset,
    input  logic start,
    input  logic overflow,
    output logic transpose,
    output logic load_direction,
    output logic clr_counter,
    output logic busy
);
    typedef enum logic [1:0] {S_IDLE, S_TPOSE, S_DONE} state_t;
    state_t state, next_state;

    always_ff @(posedge clk) begin
        if (reset) state <= S_IDLE;
        else       state <= next_state;
    end

    always_comb begin
        next_state     = state;
        transpose      = 1'b0;
        load_direction = 1'b0;
        clr_counter    = 1'b0;
        busy           = 1'b0;
        case (state)
            S_IDLE: if (start) begin
                load_direction = 1'b1;
                clr_counter    = 1'b1;
                next_state     = S_TPOSE;
            end
            S_TPOSE: begin
                transpose = 1'b1;
                busy      = 1'b1;
                if (overflow) next_state = S_DONE;
            end
            S_DONE: next_state = S_IDLE;
            default: next_state = S_IDLE;
        endcase
    end
endmodule
