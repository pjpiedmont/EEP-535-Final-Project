// 128 x 8 register file, each entry {enable, note[6:0]}.
// Two asynchronous read ports (A: sequencer step pointer, B: transposer counter)
// and one synchronous write port shared by the sequencer and the transposer.
// The sequencer owns the write port only while mode = 1 and the transposer is idle.
// Reset loads the default sequence from INIT_FILE (hex, one byte per step);
// INIT_FILE = "" makes reset clear every step to a rest.
module step_memory #(parameter INIT_FILE = "song.hex") (
    input  logic       clk,
    input  logic       reset,
    input  logic       mode,
    input  logic       transposer_busy,
    // sequencer side
    input  logic [6:0] step_num_seq,
    input  logic [6:0] note_in_seq,
    input  logic       note_en_in_seq,
    input  logic       write_note_seq,
    output logic [6:0] note_out_seq,
    output logic       note_en_out_seq,
    // transposer side
    input  logic [6:0] step_num_trans,
    input  logic [6:0] note_in_trans,
    input  logic       note_en_in_trans,
    input  logic       write_note_trans,
    output logic [6:0] note_out_trans,
    output logic       note_en_out_trans
);
    logic [7:0] ram  [0:127];
    logic [7:0] song [0:127];   // constant table: the sequence loaded on reset

    initial begin
        for (int j = 0; j < 128; j++) song[j] = 8'h00;
        if (INIT_FILE != "") $readmemh(INIT_FILE, song);
    end

    logic       sel_seq;
    logic [6:0] w_addr;
    logic [7:0] w_data;
    logic       w_en;

    assign sel_seq = mode & ~transposer_busy;
    assign w_addr  = sel_seq ? step_num_seq                      : step_num_trans;
    assign w_data  = sel_seq ? {note_en_in_seq, note_in_seq}     : {note_en_in_trans, note_in_trans};
    assign w_en    = sel_seq ? write_note_seq                    : write_note_trans;

    integer i;
    always_ff @(posedge clk) begin
        if (reset) begin
            for (i = 0; i < 128; i = i + 1) ram[i] <= song[i];
        end else if (w_en) begin
            ram[w_addr] <= w_data;
        end
    end

    assign {note_en_out_seq,   note_out_seq}   = ram[step_num_seq];
    assign {note_en_out_trans, note_out_trans} = ram[step_num_trans];
endmodule
