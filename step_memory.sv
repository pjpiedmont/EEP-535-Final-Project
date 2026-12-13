// 128 x 8 step memory in an M10K block (ram128x8port2, true dual-port), each entry {enable, note[6:0]}.
//   Port A: sequencer (step pointer).   Port B: transposer (step counter).
// Reads are synchronous: q shows the entry addressed on the previous clock edge.
// A port's write goes to the address it is reading, so a read-modify-write takes two cycles.
// Contents are loaded from ram128x8.mif when the FPGA is configured; reset does not change them.
module step_memory (
    input  logic       clk,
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
    logic [7:0] q_a, q_b;

    ram128x8port2 u_ram (
        .clock     (clk),
        .address_a (step_num_seq),
        .data_a    ({note_en_in_seq, note_in_seq}),
        .wren_a    (write_note_seq & ~transposer_busy),   // the transposer owns the memory while busy
        .q_a       (q_a),
        .address_b (step_num_trans),
        .data_b    ({note_en_in_trans, note_in_trans}),
        .wren_b    (write_note_trans),
        .q_b       (q_b)
    );

    assign {note_en_out_seq,   note_out_seq}   = q_a;
    assign {note_en_out_trans, note_out_trans} = q_b;
endmodule
