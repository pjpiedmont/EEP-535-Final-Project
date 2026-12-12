// Purely combinational: maps the four key pulses to commands depending on mode.
//   mode = 1 (edit):       btn1 next, btn2 prev, btn3 write, btn0 delete
//   mode = 0 (play/pause): btn0 play/pause toggle, btn1/btn2 transpose up/down
module button_decoder (
    input  logic mode,
    input  logic btn3, btn2, btn1, btn0,
    output logic next_step,
    output logic prev_step,
    output logic write_note,
    output logic delete_note,
    output logic play_toggle,
    output logic transpose_start,
    output logic transpose_up
);
    assign next_step       =  mode & btn1;
    assign prev_step       =  mode & btn2;
    assign write_note      =  mode & btn0;
    assign delete_note     =  mode & btn3;
    assign play_toggle     = ~mode & btn0;
    assign transpose_start = ~mode & (btn1 | btn2);
    assign transpose_up    =  btn1;
endmodule
