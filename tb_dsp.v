`timescale 1ns/1ps
`ifndef DUT
`define DUT dsp_optimized
`endif
module tb_dsp;
    reg clk=0; always #50 clk=~clk; // 10 MHz; matches initial 100 ns SDC
    reg rst_n=0;
    reg cfg_valid=0;
    wire cfg_ready;
    reg [1:0] cfg_op=0;
    reg [4:0] cfg_addr=0;
    reg signed [15:0] cfg_coeff=0;
    reg [5:0] cfg_taps=0;
    reg [1:0] cfg_mode=0;
    reg [4:0] cfg_decim=0;
    wire cfg_error;
    reg in_valid=0;
    wire in_ready;
    reg signed [15:0] in_data=0;
    wire out_valid;
    reg out_ready=0;
    wire signed [15:0] out_data;
    wire out_sat;
    wire [31:0] out_index;
    `DUT dut (
        .clk(clk),.rst_n(rst_n),.cfg_valid(cfg_valid),.cfg_ready(cfg_ready),
        .cfg_op(cfg_op),.cfg_addr(cfg_addr),.cfg_coeff(cfg_coeff),.cfg_taps(cfg_taps),
        .cfg_mode(cfg_mode),.cfg_decim(cfg_decim),.cfg_error(cfg_error),
        .in_valid(in_valid),.in_ready(in_ready),.in_data(in_data),
        .out_valid(out_valid),.out_ready(out_ready),.out_data(out_data),
        .out_sat(out_sat),.out_index(out_index)
    );
    integer cycle=0, lines=0, inputs=0, outputs=0, sat_count=0;
    integer min_latency=9999,max_latency=0, sum_latency=0;
    integer i, fd, rc, op,a,b,c,d,e,f,g,h;
    reg [2047:0] vector_file, vcd_file;
    integer trace_on=0;
    always @(posedge clk) cycle <= cycle+1;

    task fail;
        input [1023:0] why;
        begin
            $display("FAIL line=%0d cycle=%0d reason=%0s",lines,cycle,why);
            $fatal(1);
        end
    endtask
    task reset_dut;
        begin
            rst_n=0; in_valid=0; cfg_valid=0; out_ready=0;
            repeat (3) @(negedge clk);
            rst_n=1;
            @(negedge clk);
            if (out_valid!==1'b0 || in_ready!==1'b1 || cfg_ready!==1'b1)
                fail("reset/interface");
        end
    endtask
    task config_tx;
        input integer kind,address,coefficient,taps,mode,decim,error_expected;
        integer timeout;
        begin
            timeout=0;
            while (cfg_ready!==1'b1) begin
                @(negedge clk); timeout=timeout+1;
                if (timeout>100) fail("configuration readiness timeout");
            end
            cfg_valid=1; cfg_op=kind[1:0]; cfg_addr=address[4:0];
            cfg_coeff=coefficient[15:0]; cfg_taps=taps[5:0]; cfg_mode=mode[1:0];
            cfg_decim=decim[4:0];
            #1;
            if (in_ready!==1'b0) fail("configuration must have input priority");
            @(negedge clk);
            if (cfg_error!==error_expected[0]) fail("configuration error status");
            cfg_valid=0;
            @(negedge clk);
            if (cfg_error!==1'b0) fail("configuration error not a pulse");
        end
    endtask

    task sample_tx;
        input integer x,keep,y,sat,idx,stall,interval;
        integer timeout,start_cycle,lat,j;
        begin
            timeout=0;
            while (in_ready!==1'b1) begin
                @(negedge clk); timeout=timeout+1;
                if (timeout>100) fail("input readiness timeout");
            end
            start_cycle=cycle; in_data=x[15:0]; in_valid=1; out_ready=0;
            @(negedge clk);
            in_valid=0; inputs=inputs+1;
            if (keep) begin
                timeout=0;
                while (out_valid!==1'b1) begin
                    if (in_ready===1'b1) fail("missing output");
                    @(negedge clk); timeout=timeout+1;
                    if (timeout>100) fail("output timeout");
                end
                lat=cycle-start_cycle-1; // accept edge to output-valid edge
                if (lat<min_latency) min_latency=lat;
                if (lat>max_latency) max_latency=lat;
                sum_latency=sum_latency+lat;
                for (j=0;j<=stall;j=j+1) begin
                    if (out_valid!==1'b1 || out_data!==y[15:0] ||
                        out_sat!==sat[0] || out_index!==idx[31:0]) begin
                        $display("expected y=%0d sat=%0d idx=%0d, got %0d %0d %0d",
                            y,sat,idx,$signed(out_data),out_sat,out_index);
                        fail("output mismatch or backpressure instability");
                    end
                    if (in_ready!==1'b0 || cfg_ready!==1'b0)
                        fail("readiness while output pending");
                    if (j<stall) @(negedge clk);
                end
                out_ready=1;
                @(negedge clk);
                out_ready=0;
                outputs=outputs+1; sat_count=sat_count+sat;
                if (out_valid!==1'b0) fail("duplicate output");
            end else begin
                timeout=0;
                while (in_ready!==1'b1) begin
                    if (out_valid!==1'b0) fail("unexpected decimated output");
                    @(negedge clk); timeout=timeout+1;
                    if (timeout>100) fail("decimated sample timeout");
                end
                if (out_valid!==1'b0) fail("unexpected decimated output");
            end
            // Benchmark input handshakes at exactly one per interval cycles.
            if (interval>0 && cycle-start_cycle>interval) fail("missed sample interval");
            while (cycle-start_cycle<interval) @(negedge clk);
        end
    endtask

    // Independent protocol tests: configuration priority, stalled output,
    // held-valid input, reset while an output is pending, reset during MAC.
    task protocol_tests;
        begin
            reset_dut;
            cfg_valid=1; cfg_op=0; cfg_addr=0; cfg_coeff=16'sd123;
            in_valid=1; in_data=16'sd111;
            #1;
            if (cfg_ready!==1'b1 || in_ready!==1'b0) fail("priority with simultaneous valid");
            @(negedge clk); cfg_valid=0; in_valid=0;
            #1;
            if (out_valid!==1'b0 || in_ready!==1'b1) fail("phantom sample on configuration");
            // Default bypass. Input 222 remains valid through backpressure
            // and is accepted only AFTER the first output is consumed.
            @(negedge clk); in_valid=1; in_data=16'sd111;
            @(negedge clk); in_data=16'sd222;
            repeat (3) begin
                if (out_valid!==1'b1 || out_data!==16'sd111 ||
                    out_index!==32'd0 || in_ready!==1'b0) fail("stall with next input held");
                @(negedge clk);
            end
            out_ready=1;
            @(negedge clk);
            if (in_ready!==1'b1 || out_valid!==1'b0) fail("ready after output handshake");
            out_ready=0;
            @(negedge clk); in_valid=0;
            if (out_valid!==1'b1 || out_data!==16'sd222 ||
                out_index!==32'd1) fail("held-valid sample lost");
            reset_dut;
            config_tx(1,0,0,32,0,1,0);
            in_valid=1; in_data=16'sd333;
            @(negedge clk); in_valid=0;
            if (out_valid!==1'b0 || in_ready!==1'b0) fail("expected active MAC");
            reset_dut;
            repeat (35) begin
                @(negedge clk);
                if (out_valid!==1'b0) fail("stale output after reset");
            end
        end
    endtask

    initial begin
        if (!$value$plusargs("VECTORS=%s",vector_file)) vector_file="verification/functional.txt";
        if (!$value$plusargs("VCD=%s",vcd_file)) vcd_file="results/wave.vcd";
        fd=$fopen(vector_file,"r");
        if (!fd) fail("cannot open vectors");
        @(negedge clk);
        protocol_tests;
        while (!$feof(fd)) begin
            rc=$fscanf(fd,"%d %d %d %d %d %d %d %d %d\n",op,a,b,c,d,e,f,g,h);
            if (rc==9) begin
                lines=lines+1;
                case(op)
                    0: reset_dut;
                    1: config_tx(0,a,b,0,0,0,0);
                    2: config_tx(1,0,0,a,b,c,d);
                    3: config_tx(2,0,0,0,0,0,0);
                    4: sample_tx(a,b,c,d,e,f,g);
                    5: begin
                        // Open VCD only after warm-up: matched steady-state window.
                        $dumpfile(vcd_file); $dumpvars(0,dut); trace_on=1;
                        inputs=0; outputs=0; sat_count=0;
                        min_latency=9999; max_latency=0; sum_latency=0;
                    end
                    6: config_tx(3,0,0,0,0,0,1);
                    default: fail("unknown vector opcode");
                endcase
            end else if (rc!=-1) fail("malformed vector");
        end
        $fclose(fd);
        if (trace_on) $dumpoff;
        $display("PASS lines=%0d inputs=%0d outputs=%0d saturated=%0d latency_min=%0d latency_max=%0d latency_sum=%0d",
                 lines,inputs,outputs,sat_count,min_latency,max_latency,sum_latency);
        $finish;
    end
    initial begin
        #200000000;
        fail("global watchdog");
    end
endmodule
