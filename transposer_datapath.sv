// 7-bit step counter (overflow on the last step) plus +/-1 semitone clamp to 0..127.
module transposer_datapath (
    input  logic       clk,
    input  logic       reset,
    input  logic       transpose,
    input  logic       load_direction,
    input  logic       clr_counter,
    input  logic       up,
    input  logic [6:0] note_in,
    output logic [6:0] step_num,
    output logic       overflow,
    output logic [6:0] note_out
);
    // counter: cleared by reset or clr_counter, increments while transposing
    always_ff @(posedge clk) begin
        if (reset | clr_counter) step_num <= 7'd0;
        else if (transpose)      step_num <= step_num + 7'd1;
    end
    assign overflow = (step_num == 7'd127);

    // direction register
    logic dir_up;
    always_ff @(posedge clk) begin
        if (load_direction) dir_up <= up;
    end

    // +/- 1 with clamping
    logic [6:0] plus_one, minus_one;
    assign plus_one  = (note_in == 7'd127) ? 7'd127 : note_in + 7'd1;
    assign minus_one = (note_in == 7'd0)   ? 7'd0   : note_in - 7'd1;
    assign note_out  = dir_up ? plus_one : minus_one;
endmodule
