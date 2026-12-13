// Requirements 4, 7-10, 22-25, 27: pause/play/edit state machine and its outputs.
module step_sequencer_controller_tb();
    localparam CLOCK_PERIOD = 100;

    logic clk, reset, step_tick, mode, next_step, prev_step, add_note, delete_note, play_toggle;
    logic incr_step, decr_step, note_en, write_note, playing;

    step_sequencer_controller dut (.clk, .reset, .step_tick, .mode, .next_step, .prev_step,
                                   .add_note, .delete_note, .play_toggle,
                                   .incr_step, .decr_step, .note_en, .write_note, .playing);

    initial begin
        clk <= 0;
        forever #(CLOCK_PERIOD / 2) clk <= ~clk;
    end

    initial begin
        step_tick <= 0; mode <= 0; next_step <= 0; prev_step <= 0;
        add_note <= 0; delete_note <= 0; play_toggle <= 0;

        // reset -> paused
        reset <= 1; @(posedge clk); reset <= 0; #1;
        assert(!playing) else $error("not paused after reset");

        // paused: step ticks and edit buttons do nothing
        step_tick <= 1; next_step <= 1; prev_step <= 1; add_note <= 1; delete_note <= 1; #1;
        assert(!incr_step && !decr_step && !write_note) else $error("paused state produced incr/decr/write");
        @(posedge clk);
        step_tick <= 0; next_step <= 0; prev_step <= 0; add_note <= 0; delete_note <= 0; #1;
        assert(!playing) else $error("left the paused state without play_toggle or mode");

        // paused -> play
        play_toggle <= 1; @(posedge clk); play_toggle <= 0; #1;
        assert(playing) else $error("play_toggle did not start playback");

        // play: each step tick advances the step in the same cycle
        assert(!incr_step) else $error("incr_step without a step tick");
        step_tick <= 1; #1;
        assert(incr_step && !decr_step && !write_note) else $error("step tick in play did not give incr_step only");
        @(posedge clk); step_tick <= 0; #1;
        assert(playing) else $error("step tick changed the state");

        // play ignores the edit buttons
        next_step <= 1; prev_step <= 1; add_note <= 1; delete_note <= 1; #1;
        assert(!incr_step && !decr_step && !write_note) else $error("edit buttons acted while playing");
        @(posedge clk); next_step <= 0; prev_step <= 0; add_note <= 0; delete_note <= 0;

        // play -> paused, and the step is held (requirement 22)
        play_toggle <= 1; @(posedge clk); play_toggle <= 0; #1;
        assert(!playing) else $error("play_toggle did not pause");
        step_tick <= 1; #1;
        assert(!incr_step) else $error("paused: step tick advanced the step");
        @(posedge clk); step_tick <= 0;

        // play -> edit stops playback (requirement 22)
        play_toggle <= 1; @(posedge clk); play_toggle <= 0; #1;
        assert(playing) else $error("could not resume playback");
        mode <= 1; @(posedge clk); #1;
        assert(!playing) else $error("switching to edit mode did not stop playback");

        // edit: buttons drive the datapath; step ticks and play_toggle are ignored
        step_tick <= 1; #1;
        assert(!incr_step) else $error("edit mode: step tick advanced the step");
        step_tick <= 0; next_step <= 1; #1;
        assert(incr_step && !decr_step && !write_note) else $error("edit next_step: Expected incr_step only");
        next_step <= 0; prev_step <= 1; #1;
        assert(decr_step && !incr_step && !write_note) else $error("edit prev_step: Expected decr_step only");
        prev_step <= 0; add_note <= 1; #1;
        assert(write_note && note_en && !incr_step && !decr_step) else $error("edit add_note: Expected write_note with note_en=1");
        add_note <= 0; delete_note <= 1; #1;
        assert(write_note && !note_en && !incr_step && !decr_step) else $error("edit delete_note: Expected write_note with note_en=0");
        delete_note <= 0; play_toggle <= 1; @(posedge clk); play_toggle <= 0; #1;
        assert(!playing) else $error("play_toggle started playback in edit mode");

        // edit -> play mode enters the paused state (requirements 24, 25)
        mode <= 0; @(posedge clk); #1;
        assert(!playing) else $error("leaving edit mode did not enter the paused state");
        step_tick <= 1; #1;
        assert(!incr_step) else $error("paused after edit: step tick advanced the step");
        @(posedge clk); step_tick <= 0;

        // paused -> edit
        mode <= 1; @(posedge clk); #1;
        next_step <= 1; #1;
        assert(incr_step) else $error("paused -> edit: next_step did not work");
        next_step <= 0; mode <= 0; @(posedge clk);

        // reset while playing -> paused (requirement 27)
        play_toggle <= 1; @(posedge clk); play_toggle <= 0; #1;
        assert(playing) else $error("could not start playback");
        reset <= 1; @(posedge clk); reset <= 0; #1;
        assert(!playing) else $error("reset did not stop playback");

        $stop;
    end
endmodule
