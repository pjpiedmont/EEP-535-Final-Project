module transposer (
    input  logic       clk,
    input  logic       reset,
    input  logic       start,
    input  logic       up,
    input  logic [6:0] note_in,
    output logic [6:0] step_num,
    output logic [6:0] note_out,
    output logic       write_note,
    output logic       busy
);
    logic transpose, load_direction, clr_counter, overflow;

    transposer_controller u_ctrl (
        .clk, .reset, .start, .overflow,
        .transpose, .load_direction, .clr_counter, .busy
    );
    transposer_datapath u_dp (
        .clk, .reset, .transpose, .load_direction, .clr_counter,
        .up, .note_in, .step_num, .overflow, .write_note, .note_out
    );
endmodule
