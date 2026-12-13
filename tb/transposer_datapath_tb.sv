// Requirement 32: +/-1 semitone clamped to 0..127 for every note; direction latched on
// load_direction. Step counter: cleared by clr_counter or reset, counts on incr_step,
// overflow on the last step (127).
module transposer_datapath_tb();
    localparam CLOCK_PERIOD = 100;

    logic       clk, reset, incr_step, load_direction, clr_counter, up, overflow;
    logic [6:0] note_in, step_num, note_out;

    transposer_datapath dut (.clk, .reset, .incr_step, .load_direction, .clr_counter, .up,
                             .note_in, .step_num, .note_out, .overflow);

    initial begin
        clk <= 0;
        forever #(CLOCK_PERIOD / 2) clk <= ~clk;
    end

    initial begin
        incr_step <= 0; load_direction <= 0; clr_counter <= 0; up <= 0; note_in <= 0;

        reset <= 1; @(posedge clk); reset <= 0; #1;
        assert(step_num == 0 && !overflow) else $error("after reset: Expected step 0, no overflow");

        // count to 127: overflow only on the last step
        incr_step <= 1; repeat (126) @(posedge clk); #1;
        assert(step_num == 126 && !overflow) else $error("Expected step 126 without overflow, Got step %0d overflow %0d", step_num, overflow);
        @(posedge clk); incr_step <= 0; #1;
        assert(step_num == 127 && overflow) else $error("Expected step 127 with overflow, Got step %0d overflow %0d", step_num, overflow);
        repeat (2) @(posedge clk); #1;
        assert(step_num == 127) else $error("counter did not hold without incr_step");

        // clr_counter clears, and wins over incr_step
        clr_counter <= 1; incr_step <= 1; @(posedge clk); clr_counter <= 0; incr_step <= 0; #1;
        assert(step_num == 0) else $error("clr_counter did not clear the counter. Got: %0d", step_num);

        // up: every note +1, 127 clamps
        up <= 1; load_direction <= 1; @(posedge clk); load_direction <= 0; up <= 0;   // up changes after loading
        for (int n = 0; n < 128; n++) begin
            note_in <= 7'(n); #1;
            assert(note_out == ((n == 127) ? 7'd127 : 7'(n + 1))) else $error("up: note %0d -> Got: %0d", n, note_out);
        end

        // down: every note -1, 0 clamps
        up <= 0; load_direction <= 1; @(posedge clk); load_direction <= 0; up <= 1;
        for (int n = 0; n < 128; n++) begin
            note_in <= 7'(n); #1;
            assert(note_out == ((n == 0) ? 7'd0 : 7'(n - 1))) else $error("down: note %0d -> Got: %0d", n, note_out);
        end

        // reset clears the counter
        incr_step <= 1; repeat (5) @(posedge clk); incr_step <= 0;
        reset <= 1; @(posedge clk); reset <= 0; #1;
        assert(step_num == 0) else $error("reset did not clear the counter. Got: %0d", step_num);

        $stop;
    end
endmodule
