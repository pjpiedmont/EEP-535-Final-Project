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
    logic incr_step, load_direction, clr_counter, overflow;

    transposer_controller transposer_controller0 (
        // inputs
        .clk,
        .reset,
        .start,
        .overflow,
        // outputs
        .incr_step,
        .write_note,
        .load_direction,
        .clr_counter,
        .busy
    );

    transposer_datapath transposer_datapath0 (
        // inputs
        .clk,
        .reset,
        .incr_step,
        .load_direction,
        .clr_counter,
        .up,
        .note_in,
        // outputs
        .step_num,
        .overflow,
        .note_out
    );
endmodule
