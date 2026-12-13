// 7-bit step counter plus +/-1 semitone clamp to 0..127.
// The step memory has a one-cycle read latency and one address per port, so each step takes
// two cycles: phase 0 reads step_num, phase 1 writes the transposed note back to step_num and
// advances the counter. write_note and overflow (last step) are only asserted in phase 1.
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
    output logic       write_note,
    output logic [6:0] note_out
);
    // read/write phase and step counter: cleared by reset or clr_counter
    logic phase;
    always_ff @(posedge clk) begin
        if (reset | clr_counter) begin
            phase    <= 1'b0;
            step_num <= 7'd0;
        end else if (transpose) begin
            phase <= ~phase;
            if (phase) step_num <= step_num + 7'd1;
        end
    end
    assign write_note = transpose & phase;
    assign overflow   = phase & (step_num == 7'd127);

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
