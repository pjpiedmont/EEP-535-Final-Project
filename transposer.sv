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



// Requirements 5, 6, 32: one start transposes every one of the 128 steps by +/-1, clamped to
// 0..127, with the note/rest bit unchanged. The memory is a model of the block RAM's port B
// (registered address, one-cycle read latency). A second start while busy is ignored, and
// changing `up` after start has no effect.
module transposer_tb();
    localparam CLOCK_PERIOD = 100;

    logic       clk, reset, start, up, write_note, busy;
    logic [6:0] note_in, step_num, note_out;
    logic [7:0] mem  [128];
    logic [7:0] snap [128];
    logic [6:0] addr_q;
    int         busy_cycles, bad;

    transposer dut (.clk, .reset, .start, .up, .note_in, .step_num, .note_out, .write_note, .busy);

    // RAM port B model: {note_en, note}; the enable bit read is written back unchanged
    always @(posedge clk) begin
        addr_q <= step_num;
        if (write_note) mem[step_num] <= {mem[addr_q][7], note_out};
    end
    assign note_in = mem[addr_q][6:0];

    initial begin
        clk <= 0;
        forever #(CLOCK_PERIOD / 2) clk <= ~clk;
    end

    initial begin
        for (int i = 0; i < 128; i++) mem[i] = {i[0], 7'(i)};   // every note once, alternating note/rest
        start <= 0; up <= 0;
        reset <= 1; @(posedge clk); reset <= 0; @(posedge clk);

        // ---- up ----
        for (int i = 0; i < 128; i++) snap[i] = mem[i];
        up <= 1; start <= 1; @(posedge clk); start <= 0; up <= 0; #1;
        busy_cycles = 0;
        while (busy && busy_cycles < 1000) begin
            busy_cycles++;
            start <= (busy_cycles == 100);   // second start in the middle: must be ignored
            @(posedge clk); #1;
        end
        start <= 0;
        assert(busy_cycles == 256) else $error("up: Expected 256 busy cycles, Got: %0d", busy_cycles);
        bad = 0;
        for (int i = 0; i < 128; i++)
            if (mem[i] !== {snap[i][7], (snap[i][6:0] == 7'd127) ? 7'd127 : snap[i][6:0] + 7'd1}) bad++;
        assert(bad == 0) else $error("transpose up: %0d of 128 steps wrong", bad);

        // ---- down ----
        repeat (3) @(posedge clk);
        for (int i = 0; i < 128; i++) snap[i] = mem[i];
        up <= 0; start <= 1; @(posedge clk); start <= 0; up <= 1; #1;
        busy_cycles = 0;
        while (busy && busy_cycles < 1000) begin busy_cycles++; @(posedge clk); #1; end
        assert(busy_cycles == 256) else $error("down: Expected 256 busy cycles, Got: %0d", busy_cycles);
        bad = 0;
        for (int i = 0; i < 128; i++)
            if (mem[i] !== {snap[i][7], (snap[i][6:0] == 7'd0) ? 7'd0 : snap[i][6:0] - 7'd1}) bad++;
        assert(bad == 0) else $error("transpose down: %0d of 128 steps wrong", bad);

        // no writes once idle
        for (int i = 0; i < 128; i++) snap[i] = mem[i];
        repeat (20) @(posedge clk);
        bad = 0;
        for (int i = 0; i < 128; i++) if (mem[i] !== snap[i]) bad++;
        assert(bad == 0) else $error("memory changed while the transposer was idle");

        $stop;
    end
endmodule
