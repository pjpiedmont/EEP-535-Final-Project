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



// Requirements 4, 7-10, 22-25, 27, 28: controller and datapath together.
module step_sequencer_tb();
    localparam CLOCK_PERIOD = 100;

    logic       clk, reset, step_tick, mode, next_step, prev_step, add_note, delete_note, play_toggle;
    logic [6:0] current_note, note_in, step_num, note_out;
    logic       playing, note_en, write_note;
    logic [6:0] held;

    step_sequencer dut (.clk, .reset, .step_tick, .mode, .next_step, .prev_step, .add_note,
                        .delete_note, .play_toggle, .current_note, .note_in,
                        .playing, .step_num, .note_out, .note_en, .write_note);

    initial begin
        clk <= 0;
        forever #(CLOCK_PERIOD / 2) clk <= ~clk;
    end

    initial begin
        step_tick <= 0; mode <= 0; next_step <= 0; prev_step <= 0; add_note <= 0;
        delete_note <= 0; play_toggle <= 0; current_note <= 7'd40; note_in <= 7'd64;

        // reset: step 0, paused
        reset <= 1; @(posedge clk); reset <= 0; #1;
        assert(step_num == 0 && !playing) else $error("after reset: Expected step 0 paused, Got step %0d playing %0d", step_num, playing);

        // play: 3 step ticks -> step 3
        play_toggle <= 1; @(posedge clk); play_toggle <= 0;
        step_tick <= 1; repeat (3) @(posedge clk); step_tick <= 0; #1;
        assert(step_num == 3) else $error("3 ticks while playing: Expected step 3, Got: %0d", step_num);

        // pause holds the step (requirement 22)
        play_toggle <= 1; @(posedge clk); play_toggle <= 0;
        step_tick <= 1; repeat (5) @(posedge clk); step_tick <= 0; #1;
        assert(step_num == 3 && !playing) else $error("paused: step moved to %0d", step_num);

        // resume continues from the same step (requirement 23)
        play_toggle <= 1; @(posedge clk); play_toggle <= 0;
        step_tick <= 1; @(posedge clk); step_tick <= 0; #1;
        assert(step_num == 4 && playing) else $error("resume: Expected step 4 playing, Got step %0d", step_num);

        // play -> edit holds the step (requirement 22); edit -> play mode is paused at that step (24, 25)
        mode <= 1; @(posedge clk);
        step_tick <= 1; repeat (5) @(posedge clk); step_tick <= 0; #1;
        assert(step_num == 4 && !playing) else $error("edit: Expected step 4 held, Got: %0d", step_num);
        mode <= 0; @(posedge clk);
        step_tick <= 1; repeat (5) @(posedge clk); step_tick <= 0; #1;
        assert(step_num == 4 && !playing) else $error("back from edit: Expected paused at step 4, Got step %0d playing %0d", step_num, playing);

        // edit: next, prev, wrap 0 <-> 127 (requirements 9, 10, 28)
        mode <= 1; @(posedge clk);
        next_step <= 1; @(posedge clk); next_step <= 0; #1;
        assert(step_num == 5) else $error("next: Expected 5, Got: %0d", step_num);
        prev_step <= 1; repeat (6) @(posedge clk); prev_step <= 0; #1;
        assert(step_num == 127) else $error("prev from 0: Expected wrap to 127, Got: %0d", step_num);
        next_step <= 1; @(posedge clk); next_step <= 0; #1;
        assert(step_num == 0) else $error("next from 127: Expected wrap to 0, Got: %0d", step_num);

        // edit: write a note and mark a rest (requirements 7, 8)
        add_note <= 1; #1;
        assert(write_note && note_en && note_out == 7'd64) else $error("add_note: Expected write of note 64 with note_en=1");
        add_note <= 0; delete_note <= 1; #1;
        assert(write_note && !note_en && note_out == 7'd40) else $error("delete_note: Expected write of the stored note with note_en=0");
        delete_note <= 0;

        // playback wraps 127 -> 0 (requirement 28)
        prev_step <= 1; @(posedge clk); prev_step <= 0;   // step 127
        mode <= 0; @(posedge clk);
        play_toggle <= 1; @(posedge clk); play_toggle <= 0;
        step_tick <= 1; @(posedge clk); step_tick <= 0; #1;
        assert(step_num == 0) else $error("playback from 127: Expected wrap to 0, Got: %0d", step_num);

        // reset while playing at a nonzero step -> step 0, paused (requirement 27)
        step_tick <= 1; repeat (7) @(posedge clk); step_tick <= 0;
        reset <= 1; @(posedge clk); reset <= 0; #1;
        assert(step_num == 0 && !playing) else $error("reset while playing: Expected step 0 paused, Got step %0d playing %0d", step_num, playing);

        $stop;
    end
endmodule
