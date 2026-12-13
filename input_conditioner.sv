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
