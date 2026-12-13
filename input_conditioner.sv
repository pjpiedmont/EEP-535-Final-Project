module input_conditioner (
	input  logic       clk,
	input  logic [3:0] KEY,
	input  logic [9:0] SW,
	output logic       reset,
	output logic       mode,
	output logic [6:0] note_in,
	output logic [3:0] key_pulse
);
	logic [3:0] key_sync;

    // synchronize inputs ----------------------------------------------------------------------------------------------

    synchronizer #(.WIDTH(1)) synchronizer_reset (
        .clk,
        .in_async(SW[8]),
        .out_sync(reset)
    );

    synchronizer #(.WIDTH(1)) synchronizer_mode (
        .clk,
        .in_async(SW[9]),
        .out_sync(mode)
    );

    synchronizer #(.WIDTH(7)) synchronizer_note_in (
        .clk,
        .in_async(SW[6:0]),
        .out_sync(note_in)
    );

    synchronizer #(.WIDTH(4)) synchronizer_key (
        .clk,
        .in_async(KEY),
        .out_sync(key_sync)
    );

	// convert button presses to pulses --------------------------------------------------------------------------------

    edge_detector #(
        .DETECT_RISING_EDGE(0),
        .DETECT_FALLING_EDGE(1)
    ) edge_detector_key3 (
        .clk,
        .reset,
        .in(key_sync[3]),
        .out(key_pulse[3])
    );

    edge_detector #(
        .DETECT_RISING_EDGE(0),
        .DETECT_FALLING_EDGE(1)
    ) edge_detector_key2 (
        .clk,
        .reset,
        .in(key_sync[2]),
        .out(key_pulse[2])
    );

    edge_detector #(
        .DETECT_RISING_EDGE(0),
        .DETECT_FALLING_EDGE(1)
    ) edge_detector_key1 (
        .clk,
        .reset,
        .in(key_sync[1]),
        .out(key_pulse[1])
    );

    edge_detector #(
        .DETECT_RISING_EDGE(0),
        .DETECT_FALLING_EDGE(1)
    ) edge_detector_key0 (
        .clk,
        .reset,
        .in(key_sync[0]),
        .out(key_pulse[0])
    );
endmodule



// Requirements 1-3 and 40: SW[8], SW[9] and SW[6:0] reach reset, mode and note_in through
// two-flip-flop synchronizers. Requirement 34: each KEY press (active low) gives exactly one
// one-cycle pulse, however long the key is held, and releasing it gives none.
module input_conditioner_tb();
    localparam CLOCK_PERIOD = 100;

    logic       clk;
    logic [3:0] KEY;
    logic [9:0] SW;
    logic       reset, mode;
    logic [6:0] note_in;
    logic [3:0] key_pulse;
    int         pulses [4];

    input_conditioner dut (.clk, .KEY, .SW, .reset, .mode, .note_in, .key_pulse);

    initial begin
        clk <= 0;
        forever #(CLOCK_PERIOD / 2) clk <= ~clk;
    end

    // count the clock cycles in which each pulse output is high
    always @(posedge clk)
        for (int k = 0; k < 4; k++) if (key_pulse[k] === 1'b1) pulses[k]++;

    initial begin
        KEY <= 4'hF; SW <= 10'b0;

        // reset: two clocks from SW[8] to reset, in both directions
        SW[8] <= 1;
        @(posedge clk); #1;
        assert(reset !== 1'b1) else $error("reset asserted after only one clock; expected a two-flip-flop delay");
        @(posedge clk); #1;
        assert(reset == 1) else $error("reset not asserted two clocks after SW[8] went high");
        repeat (3) @(posedge clk);
        SW[8] <= 0;
        @(posedge clk); #1;
        assert(reset == 1) else $error("reset released after only one clock; expected a two-flip-flop delay");
        @(posedge clk); #1;
        assert(reset == 0) else $error("reset not released two clocks after SW[8] went low");

        // mode and note input: two clocks from the switches
        SW[9] <= 1; SW[6:0] <= 7'h55;
        @(posedge clk); #1;
        assert(mode == 0 && note_in != 7'h55) else $error("mode/note_in changed after only one clock");
        @(posedge clk); #1;
        assert(mode == 1) else $error("mode did not follow SW[9] after two clocks. Expected: 1, Got: %0d", mode);
        assert(note_in == 7'h55) else $error("note_in did not follow SW[6:0] after two clocks. Expected: 55, Got: %0h", note_in);
        SW[9] <= 0; SW[6:0] <= 7'h2A;
        repeat (2) @(posedge clk); #1;
        assert(mode == 0 && note_in == 7'h2A) else $error("mode/note_in did not follow the switches back");

        // pulse timing: KEY0 pressed -> pulse three clocks later (2 sync + edge detect), one cycle wide
        for (int j = 0; j < 4; j++) pulses[j] = 0;
        KEY[0] <= 0;
        repeat (2) @(posedge clk); #1;
        assert(key_pulse[0] == 0) else $error("KEY0 pulse came before the input was synchronized");
        @(posedge clk); #1;
        assert(key_pulse[0] == 1) else $error("KEY0 pulse not seen three clocks after the press");
        @(posedge clk); #1;
        assert(key_pulse[0] == 0) else $error("KEY0 pulse is longer than one cycle");
        KEY[0] <= 1; repeat (10) @(posedge clk);

        // every key: one pulse while held for a long time, none on release, none on the other keys
        for (int k = 0; k < 4; k++) begin
            for (int j = 0; j < 4; j++) pulses[j] = 0;
            KEY[k] <= 0; repeat (20) @(posedge clk);
            assert(pulses[k] == 1) else $error("KEY%0d held: expected exactly 1 pulse, Got: %0d", k, pulses[k]);
            KEY[k] <= 1; repeat (20) @(posedge clk);
            assert(pulses[k] == 1) else $error("KEY%0d release produced a pulse", k);
            for (int j = 0; j < 4; j++)
                if (j != k) assert(pulses[j] == 0) else $error("KEY%0d press produced a pulse on key_pulse[%0d]", k, j);
        end

        // a press only one clock long still gives exactly one pulse
        for (int j = 0; j < 4; j++) pulses[j] = 0;
        KEY[1] <= 0; @(posedge clk); KEY[1] <= 1;
        repeat (10) @(posedge clk);
        assert(pulses[1] == 1) else $error("one-clock KEY1 press: expected 1 pulse, Got: %0d", pulses[1]);

        // a key held down through reset does not produce a pulse when reset is released
        KEY[2] <= 0; repeat (10) @(posedge clk);
        SW[8] <= 1; repeat (5) @(posedge clk);
        for (int j = 0; j < 4; j++) pulses[j] = 0;
        SW[8] <= 0; repeat (10) @(posedge clk);
        KEY[2] <= 1; repeat (10) @(posedge clk);
        assert(pulses[2] == 0) else $error("KEY2 held through reset produced %0d pulse(s)", pulses[2]);

        $stop;
    end
endmodule