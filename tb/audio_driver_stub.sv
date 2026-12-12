// Simulation stub: emits an 'advance' pulse every ADV_PERIOD clocks.
module audio_driver #(parameter ADV_PERIOD = 1042) (
    input CLOCK_50, input reset,
    input [23:0] dac_left, dac_right,
    output [23:0] adc_left, adc_right,
    output reg advance,
    output FPGA_I2C_SCLK, inout FPGA_I2C_SDAT, output AUD_XCK,
    input AUD_DACLRCK, AUD_ADCLRCK, AUD_BCLK, AUD_ADCDAT, output AUD_DACDAT
);
    integer c = 0;
    always @(posedge CLOCK_50) begin
        if (reset || c == ADV_PERIOD-1) c <= 0; else c <= c + 1;
        advance <= (!reset && c == ADV_PERIOD-2);
    end
    assign adc_left = 0, adc_right = 0, FPGA_I2C_SCLK = 0, AUD_XCK = 0, AUD_DACDAT = 0;
endmodule
