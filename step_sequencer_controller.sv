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
    typedef enum logic [1:0] { S_PAUSE, S_PLAY, S_EDIT } state_t;
    state_t ps, ns;

    // DFFs
    always_ff @(posedge clk) begin
        if (reset) ps <= S_PAUSE;
        else       ps <= ns;
    end

    // next state logic
    always_comb begin
        ns = ps;  // default to no change

        case (ps)
            S_PAUSE: begin
                if (mode)             ns = S_EDIT;
                else if (play_toggle) ns = S_PLAY;
            end

            S_PLAY: begin
                if (mode)             ns = S_EDIT;
                else if (play_toggle) ns = S_PAUSE;
            end

            S_EDIT: begin
                if (!mode) ns = S_PAUSE;
            end

            default: ns = S_PAUSE;
        endcase
    end

    // Mealy output logic
    always_comb begin
        // default values
        incr_step = 1'b0;
        decr_step = 1'b0;
        note_en   = 1'b0;
        write_note = 1'b0;

        case (ps)
        	// no outputs in S_PAUSE

            S_PLAY: if (step_tick) incr_step = 1'b1;

            S_EDIT: begin
                if (next_step)      incr_step = 1'b1;
                else if (prev_step) decr_step = 1'b1;
                else if (add_note) begin
                    write_note = 1'b1;
                    note_en    = 1'b1;
                end else if (delete_note) begin
                    write_note = 1'b1;
                end
            end
        endcase
    end

    // Moore output logic
    assign playing = (ps == S_PLAY);
endmodule
