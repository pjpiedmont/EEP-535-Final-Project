module step_memory (
    input  logic       clk,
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
    // inputs are registered, so outputs are delayed by one clock cycle
    ram128x8port2 u_ram (
        .clock(clk),
        .address_a(step_num_seq),
        .data_a({note_en_in_seq, note_in_seq}),
        .wren_a(write_note_seq),
        .q_a({note_en_out_seq,   note_out_seq}),
        .address_b(step_num_trans),
        .data_b({note_en_in_trans, note_in_trans}),
        .wren_b(write_note_trans),
        .q_b({note_en_out_trans, note_out_trans})
    );
endmodule
