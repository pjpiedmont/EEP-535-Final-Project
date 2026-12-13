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



// Requirements 18-20: each step stores {note/rest bit, 7-bit note}; the sequencer port (A) and
// the transposer port (B) share one memory; port A can read while port B writes. Reads have a
// one-cycle latency (registered address). Needs the altera_mf library (altsyncram) and
// ram128x8.mif in the simulation directory.
module step_memory_tb();
    timeunit 1ns; timeprecision 1ps;   // the RAM simulation model has its own timescale
    localparam CLOCK_PERIOD = 100;

    logic       clk;
    logic [6:0] step_num_seq, note_in_seq, note_out_seq;
    logic [6:0] step_num_trans, note_in_trans, note_out_trans;
    logic       note_en_in_seq, write_note_seq, note_en_out_seq;
    logic       note_en_in_trans, write_note_trans, note_en_out_trans;

    step_memory dut (.clk,
                     .step_num_seq, .note_in_seq, .note_en_in_seq, .write_note_seq,
                     .note_out_seq, .note_en_out_seq,
                     .step_num_trans, .note_in_trans, .note_en_in_trans, .write_note_trans,
                     .note_out_trans, .note_en_out_trans);

    initial begin
        clk <= 0;
        forever #(CLOCK_PERIOD / 2) clk <= ~clk;
    end

    initial begin
        step_num_seq <= 0; note_in_seq <= 0; note_en_in_seq <= 0; write_note_seq <= 0;
        step_num_trans <= 0; note_in_trans <= 0; note_en_in_trans <= 0; write_note_trans <= 0;
        @(posedge clk);

        // sequencer port: write step 5 = note 60, then read it back
        step_num_seq <= 7'd5; note_in_seq <= 7'd60; note_en_in_seq <= 1; write_note_seq <= 1;
        @(posedge clk); write_note_seq <= 0;
        @(posedge clk); #1;
        assert({note_en_out_seq, note_out_seq} == {1'b1, 7'd60}) else $error("port A: Expected {1,60} at step 5, Got {%0d,%0d}", note_en_out_seq, note_out_seq);

        // transposer port: write step 10 = rest with note 72
        step_num_trans <= 7'd10; note_in_trans <= 7'd72; note_en_in_trans <= 0; write_note_trans <= 1;
        @(posedge clk); write_note_trans <= 0;

        // port A reads what port B wrote, with one cycle of latency
        step_num_seq <= 7'd10; #1;
        assert(note_out_seq == 7'd60) else $error("port A output changed before the clock edge (address should be registered)");
        @(posedge clk); #1;
        assert({note_en_out_seq, note_out_seq} == {1'b0, 7'd72}) else $error("port A: Expected {0,72} written by port B, Got {%0d,%0d}", note_en_out_seq, note_out_seq);

        // requirement 20: port A reads step 5 in the same cycle port B writes step 20
        step_num_seq <= 7'd5;
        step_num_trans <= 7'd20; note_in_trans <= 7'd1; note_en_in_trans <= 1; write_note_trans <= 1;
        @(posedge clk); #1;
        write_note_trans <= 0;
        assert({note_en_out_seq, note_out_seq} == {1'b1, 7'd60}) else $error("port A read during a port B write: Expected {1,60}, Got {%0d,%0d}", note_en_out_seq, note_out_seq);
        @(posedge clk); #1;
        assert({note_en_out_trans, note_out_trans} == {1'b1, 7'd1}) else $error("port B: Expected {1,1} at step 20, Got {%0d,%0d}", note_en_out_trans, note_out_trans);

        // both ports read different steps at the same time
        step_num_seq <= 7'd20; step_num_trans <= 7'd5;
        @(posedge clk); #1;
        assert({note_en_out_seq, note_out_seq} == {1'b1, 7'd1}) else $error("port A: Expected {1,1} at step 20");
        assert({note_en_out_trans, note_out_trans} == {1'b1, 7'd60}) else $error("port B: Expected {1,60} at step 5");

        // every step stores a full 8-bit word (note 0..127 and the note/rest bit)
        for (int i = 0; i < 128; i++) begin
            step_num_trans <= 7'(i); note_in_trans <= 7'(127 - i); note_en_in_trans <= i[0]; write_note_trans <= 1;
            @(posedge clk);
        end
        write_note_trans <= 0;
        for (int i = 0; i < 128; i++) begin
            step_num_seq <= 7'(i);
            @(posedge clk); #1;
            assert({note_en_out_seq, note_out_seq} == {i[0], 7'(127 - i)}) else $error("step %0d: Expected {%0d,%0d}, Got {%0d,%0d}", i, i[0], 127 - i, note_en_out_seq, note_out_seq);
        end

        $stop;
    end
endmodule
