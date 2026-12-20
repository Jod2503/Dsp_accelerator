module dsp_optimized(
    input wire clk, input wire rst_n,
    input wire cfg_valid, output wire cfg_ready,
    input wire [1:0] cfg_op, input wire [4:0] cfg_addr,
    input wire signed [15:0] cfg_coeff,
    input wire [5:0] cfg_taps, input wire [1:0] cfg_mode,
    input wire [4:0] cfg_decim, output wire cfg_error,
    input wire in_valid, output wire in_ready, input wire signed [15:0] in_data,
    output wire out_valid, input wire out_ready,
    output wire signed [15:0] out_data,
    output wire out_sat, output wire [31:0] out_index
);
    dsp_core #(.OPTIMIZED(1)) core(
        .clk(clk),
        .rst_n(rst_n),
        .cfg_valid(cfg_valid),
        .cfg_ready(cfg_ready),
        .cfg_op(cfg_op),
        .cfg_addr(cfg_addr),
        .cfg_coeff(cfg_coeff),
        .cfg_taps(cfg_taps),
        .cfg_mode(cfg_mode),
        .cfg_decim(cfg_decim),
        .cfg_error(cfg_error),
        .in_valid(in_valid),
        .in_ready(in_ready),
        .in_data(in_data),
        .out_valid(out_valid),
        .out_ready(out_ready),
        .out_data(out_data),
        .out_sat(out_sat),
        .out_index(out_index)
    );
endmodule
