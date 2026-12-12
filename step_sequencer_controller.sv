// Main ASMD: S_PAUSE / S_PLAY / S_EDIT.
//   playing is a Moore output (asserted in S_PLAY).
//   incr_step / decr_step / write_note / note_en are Mealy outputs (default 0).
module step_sequencer_controller (
    input  logic clk,
    input  logic reset,
    input  logic step_tick,
    input  logic mode,
    input  logic next_step,
    input  logic prev_step,
    input  logic add_note,
    input  logic delete_note,
    input  logic play_toggle,
    output logic incr_step,
    output logic decr_step,
    output logic note_en,
    output logic write_note,
    output logic playing
);
    typedef enum logic [1:0] {S_PAUSE, S_PLAY, S_EDIT} state_t;
    state_t state, next_state;

    always_ff @(posedge clk) begin
        if (reset) state <= S_PAUSE;
        else       state <= next_state;
    end

    always_comb begin
        next_state = state;
        incr_step  = 1'b0;
        decr_step  = 1'b0;
        note_en    = 1'b0;
        write_note = 1'b0;
        playing    = (state == S_PLAY);

        case (state)
            S_PAUSE: begin
                if (mode)             next_state = S_EDIT;
                else if (play_toggle) next_state = S_PLAY;
            end
            S_PLAY: begin
                if (mode)             next_state = S_EDIT;
                else if (play_toggle) next_state = S_PAUSE;
                else if (step_tick)   incr_step  = 1'b1;
            end
            S_EDIT: begin
                if (!mode) next_state = S_PAUSE;
                else if (next_step)    incr_step = 1'b1;
                else if (prev_step)    decr_step = 1'b1;
                else if (add_note) begin
                    write_note = 1'b1;
                    note_en    = 1'b1;
                end else if (delete_note) begin
                    write_note = 1'b1;       // note_en stays 0, note bits are kept
                end
            end
            default: next_state = S_PAUSE;
        endcase
    end
endmodule
