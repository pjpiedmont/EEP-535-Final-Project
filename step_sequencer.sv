module step_sequencer (
    input  logic       clk,
    input  logic       reset,
    input  logic       step_tick,
    input  logic       mode,
    input  logic       next_step,
    input  logic       prev_step,
    input  logic       add_note,
    input  logic       delete_note,
    input  logic       play_toggle,
    input  logic [6:0] current_note,
    input  logic [6:0] note_in,
    output logic       playing,
    output logic [6:0] step_num,
    output logic [6:0] note_out,
    output logic       note_en,
    output logic       write_note
);
    logic incr_step, decr_step;

    step_sequencer_controller step_sequencer_controller0 (
        // inputs
        .clk,
        .reset,
        .step_tick,
        .mode,
        .next_step,
        .prev_step,
        .add_note,
        .delete_note,
        .play_toggle,
        // outputs
        .incr_step,
        .decr_step,
        .note_en,
        .write_note,
        .playing
    );

    step_sequencer_datapath step_sequencer_datapath0 (
        // inputs
        .clk,
        .reset,
        .incr_step,
        .decr_step,
        .current_note,
        .note_in,
        .note_en,
        // outputs
        .step_num,
        .note_out
    );
endmodule
