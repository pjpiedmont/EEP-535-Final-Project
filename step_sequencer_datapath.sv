module step_sequencer_datapath (
    input  logic       clk,
    input  logic       reset,
    input  logic       incr_step,
    input  logic       decr_step,
    input  logic [6:0] current_note,
    input  logic [6:0] note_in,
    input  logic       note_en,
    output logic [6:0] step_num,
    output logic [6:0] note_out
);
    always_ff @(posedge clk) begin
        if (reset)          step_num <= 7'd0;
        else if (incr_step) step_num <= step_num + 7'd1;
        else if (decr_step) step_num <= step_num - 7'd1;
    end

    assign note_out = note_en ? note_in : current_note;
endmodule



// Requirements 9, 10, 27, 28: step counter resets to 0, counts up/down, wraps 127 <-> 0 and holds
// otherwise. Requirements 7, 8: the note written is note_in for a note, or the stored note for a rest.
module step_sequencer_datapath_tb();
    localparam CLOCK_PERIOD = 100;

    logic       clk, reset, incr_step, decr_step, note_en;
    logic [6:0] current_note, note_in, step_num, note_out;

    step_sequencer_datapath dut (.clk, .reset, .incr_step, .decr_step, .current_note, .note_in,
                                 .note_en, .step_num, .note_out);

    initial begin
        clk <= 0;
        forever #(CLOCK_PERIOD / 2) clk <= ~clk;
    end

    initial begin
        incr_step <= 0; decr_step <= 0; note_en <= 0; current_note <= 7'd10; note_in <= 7'd99;

        reset <= 1; @(posedge clk); reset <= 0; #1;
        assert(step_num == 0) else $error("step_num not 0 after reset. Got: %0d", step_num);

        incr_step <= 1; repeat (5) @(posedge clk); incr_step <= 0; #1;
        assert(step_num == 5) else $error("5 increments: Expected: 5, Got: %0d", step_num);

        repeat (3) @(posedge clk); #1;
        assert(step_num == 5) else $error("step_num did not hold with no incr/decr. Got: %0d", step_num);

        decr_step <= 1; repeat (2) @(posedge clk); decr_step <= 0; #1;
        assert(step_num == 3) else $error("2 decrements: Expected: 3, Got: %0d", step_num);

        incr_step <= 1; decr_step <= 1; @(posedge clk); incr_step <= 0; decr_step <= 0; #1;
        assert(step_num == 4) else $error("incr_step should win over decr_step. Expected: 4, Got: %0d", step_num);

        // wrap 0 -> 127 going backward
        decr_step <= 1; repeat (4) @(posedge clk); #1;
        assert(step_num == 0) else $error("Expected: 0, Got: %0d", step_num);
        @(posedge clk); decr_step <= 0; #1;
        assert(step_num == 127) else $error("decrement from 0 should wrap to 127. Got: %0d", step_num);

        // wrap 127 -> 0 going forward
        incr_step <= 1; @(posedge clk); incr_step <= 0; #1;
        assert(step_num == 0) else $error("increment from 127 should wrap to 0. Got: %0d", step_num);

        // reset from a nonzero step
        incr_step <= 1; repeat (9) @(posedge clk); incr_step <= 0;
        reset <= 1; @(posedge clk); reset <= 0; #1;
        assert(step_num == 0) else $error("reset did not return step_num to 0. Got: %0d", step_num);

        // note mux: write note_in for a note, keep the stored note for a rest
        note_en <= 1; #1;
        assert(note_out == 7'd99) else $error("note_en=1: Expected note_in (99), Got: %0d", note_out);
        note_en <= 0; #1;
        assert(note_out == 7'd10) else $error("note_en=0: Expected current_note (10), Got: %0d", note_out);

        $stop;
    end
endmodule
