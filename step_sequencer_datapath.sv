// Step counter (wraps 127 <-> 0) and the note/enable value to be written.
// A delete (note_en_in = 0) re-writes current_note so only the enable bit changes.
module step_sequencer_datapath (
    input  logic       clk,
    input  logic       reset,
    input  logic       incr_step,
    input  logic       decr_step,
    input  logic [6:0] current_note,
    input  logic [6:0] note_in,
    input  logic       note_en_in,
    output logic [6:0] step_num,
    output logic [6:0] note_out,
    output logic       note_en_out
);
    always_ff @(posedge clk) begin
        if (reset)          step_num <= 7'd0;
        else if (incr_step) step_num <= step_num + 7'd1;
        else if (decr_step) step_num <= step_num - 7'd1;
    end

    assign note_out    = note_en_in ? note_in : current_note;
    assign note_en_out = note_en_in;
endmodule
