// Configurable, single-clock, signed Q1.15 streaming FIR/decimator.
// OPTIMIZED=0 reference direct MAC, OPTIMIZED=1 symmetric/skip/isolation design.
module dsp_core #(
    parameter OPTIMIZED = 1
)(
    input wire clk, input wire rst_n,
    input wire cfg_valid, output wire cfg_ready,
    input wire [1:0] cfg_op, input wire [4:0] cfg_addr,
    input wire signed [15:0] cfg_coeff,
    input wire [5:0] cfg_taps, input wire [1:0] cfg_mode,
    input wire [4:0] cfg_decim, output reg cfg_error,
    input wire in_valid, output wire in_ready, input wire signed [15:0] in_data,
    output wire out_valid, input wire out_ready,
    output reg signed [15:0] out_data,
    output reg out_sat, output reg [31:0] out_index
);
    localparam IDLE=2'd0, MAC=2'd1, OUTPUT=2'd2;
    localparam GENERAL=2'd0, SYMMETRIC=2'd1, BYPASS=2'd2;
    reg [1:0] state, mode;
    reg [5:0] taps;
    reg [4:0] decimation, phase, mac_index;
    reg [31:0] sample_index;
    reg keep_sample;
    reg signed [15:0] history [0:31];
    reg signed [15:0] coeff [0:31];
    reg signed [39:0] accum;
    integer i;

    assign cfg_ready = rst_n && (state == IDLE);
    assign in_ready = cfg_ready && !cfg_valid;
    assign out_valid = rst_n && (state == OUTPUT);

    // The configuration defines symmetric coefficients by reflection, so
    // symmetry is structural; a software symmetry check is not required.
    wire [5:0] mirror_ext = taps - 6'd1 - {1'b0, mac_index};
    wire [4:0] mirror = mirror_ext[4:0];
    wire [4:0] coeff_address = (mode == SYMMETRIC && mirror < mac_index)
                              ? mirror : mac_index;
    wire [5:0] half_count = (taps + 6'd1) >> 1;
    wire paired = (OPTIMIZED != 0) && (mode == SYMMETRIC);
    wire last_term = paired ? ({1'b0,mac_index} == half_count - 6'd1)
                            : ({1'b0,mac_index} == taps - 6'd1);

    wire signed [15:0] a_raw = history[mac_index];
    wire signed [15:0] b_raw = history[mirror];
    wire signed [16:0] a_ext = {a_raw[15], a_raw};
    wire signed [16:0] b_ext = {b_raw[15], b_raw};
    wire signed [16:0] term_raw = (paired && (mac_index != mirror))
                                ? a_ext + b_ext : a_ext;
    wire signed [15:0] c_raw = coeff[coeff_address];
    wire signed [16:0] mul_a = ((OPTIMIZED != 0) && state != MAC) ? 17'sd0 : term_raw;
    wire signed [15:0] mul_b = ((OPTIMIZED != 0) && state != MAC) ? 16'sd0 : c_raw;
    // Explicit signed product width and sign extension prevent truncation.
    wire signed [32:0] product = mul_a * mul_b;
    wire signed [39:0] product_ext = {{7{product[32]}},product};
    wire signed [39:0] sum_next = accum + product_ext;

    // Round to nearest, ties away from zero, then saturate to signed 16-bit.
    // The extra sign bit makes negation safe even at the accumulator minimum.
    function signed [40:0] rounded;
        input signed [39:0] value;
        reg signed [40:0] wide;
        begin
            wide = {value[39],value};
            if (wide < 0)
                rounded = -(((-wide) + 41'sd16384) >>> 15);
            else
                rounded = (wide + 41'sd16384) >>> 15;
        end
    endfunction
    wire signed [40:0] rounded_sum = rounded(sum_next);

    always @(posedge clk) begin
        if (!rst_n) begin
            state <= IDLE; mode <= BYPASS; taps <= 6'd1;
            decimation <= 5'd1; phase <= 5'd0; mac_index <= 5'd0;
            sample_index <= 32'd0; keep_sample <= 1'b0;
            accum <= 40'sd0; cfg_error <= 1'b0;
            out_data <= 16'sd0; out_sat <= 1'b0; out_index <= 32'd0;
            for (i=0;i<32;i=i+1) begin
                history[i] <= 16'sd0;
                coeff[i] <= 16'sd0;
            end
        end else begin
            cfg_error <= 1'b0;
            case (state)
                IDLE: begin
                    if (cfg_valid) begin
                        case (cfg_op)
                            2'd0: coeff[cfg_addr] <= cfg_coeff;
                            2'd1: begin
                                if ((cfg_taps >= 6'd1) && (cfg_taps <= 6'd32) &&
                                    (cfg_mode <= BYPASS) &&
                                    (cfg_decim >= 5'd1) && (cfg_decim <= 5'd16)) begin
                                    taps <= cfg_taps; mode <= cfg_mode;
                                    decimation <= cfg_decim;
                                    phase <= 5'd0; sample_index <= 32'd0;
                                    for (i=0;i<32;i=i+1) history[i] <= 16'sd0;
                                end else cfg_error <= 1'b1;
                            end
                            2'd2: begin
                                phase <= 5'd0; sample_index <= 32'd0;
                                for (i=0;i<32;i=i+1) history[i] <= 16'sd0;
                            end
                            default: cfg_error <= 1'b1;
                        endcase
                    end else if (in_valid) begin
                        for (i=31;i>0;i=i-1) history[i] <= history[i-1];
                        history[0] <= in_data;
                        sample_index <= sample_index + 32'd1;
                        out_index <= sample_index;
                        keep_sample <= (phase == 5'd0);
                        if (phase == decimation - 5'd1) phase <= 5'd0;
                        else phase <= phase + 5'd1;
                        if (mode == BYPASS) begin
                            if (phase == 5'd0) begin
                                out_data <= in_data; out_sat <= 1'b0; state <= OUTPUT;
                            end
                        end else if ((OPTIMIZED == 0) || phase == 5'd0) begin
                            accum <= 40'sd0; mac_index <= 5'd0; state <= MAC;
                        end
                    end
                end
                MAC: begin
                    accum <= sum_next;
                    if (last_term) begin
                        if (keep_sample) begin
                            if (rounded_sum > 41'sd32767) begin
                                out_data <= 16'sh7fff; out_sat <= 1'b1;
                            end else if (rounded_sum < -41'sd32768) begin
                                out_data <= 16'sh8000; out_sat <= 1'b1;
                            end else begin
                                out_data <= rounded_sum[15:0]; out_sat <= 1'b0;
                            end
                            state <= OUTPUT;
                        end else state <= IDLE;
                    end else mac_index <= mac_index + 5'd1;
                end
                OUTPUT: if (out_ready) state <= IDLE;
                default: state <= IDLE;
            endcase
        end
    end
endmodule
