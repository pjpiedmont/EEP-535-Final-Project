module edge_detector #(
	parameter bit DETECT_RISING_EDGE = 1'b1,
	parameter bit DETECT_FALLING_EDGE = 1'b0
)(
	input  logic clk,
	input  logic reset,
	input  logic in,
	output logic out
);
	typedef enum logic [1:0] { LOW, RISE, HIGH, FALL } state_t;
	state_t ps, ns;

	// output logic - Moore machine
	always_comb begin
		case (ps)
			RISE: out = DETECT_RISING_EDGE;
			FALL: out = DETECT_FALLING_EDGE;
            default: out = 1'b0;
		endcase
	end

	// next state logic
	always_comb begin
		unique case ({ ps, in })
			{ LOW, 1'b0 }:  ns = LOW;
			{ LOW, 1'b1 }:  ns = RISE;
			{ RISE, 1'b0 }: ns = FALL;
			{ RISE, 1'b1 }: ns = HIGH;
			{ HIGH, 1'b0 }: ns = FALL;
			{ HIGH, 1'b1 }: ns = HIGH;
			{ FALL, 1'b0 }: ns = LOW;
			{ FALL, 1'b1 }: ns = RISE;
		endcase
	end

	// DFFs
	always_ff @(posedge clk) begin
		if (reset)
			ps <= in ? HIGH : LOW;
		else
			ps <= ns;
	end
endmodule
