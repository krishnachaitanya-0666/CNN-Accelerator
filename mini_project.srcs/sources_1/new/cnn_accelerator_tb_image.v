`timescale 1ns/1ps
module cnn_accelerator_tb_image;
    localparam DATA_WIDTH=8, WEIGHT_WIDTH=8, ACC_WIDTH=32, OFMAP_WIDTH=16;
    localparam KERNEL_SIZE=3, PAD=1, STRIDE=1;
    parameter IMG_H=64, IMG_W=64, IN_CH=1, OUT_CH=1;

    reg clk, rst_n, start;
    wire busy, done;
    reg ifmap_wr_en=0, weight_wr_en=0, bias_wr_en=0;
    reg [31:0] ifmap_wr_addr=0, weight_wr_addr=0; reg [3:0] bias_wr_addr=0;
    reg [DATA_WIDTH-1:0] ifmap_wr_data=0;
    reg signed [WEIGHT_WIDTH-1:0] weight_wr_data=0;
    reg signed [ACC_WIDTH-1:0] bias_wr_data=0;
    reg [31:0] pooled_rd_addr=0; wire [OFMAP_WIDTH-1:0] pooled_rd_data;
    wire [31:0] cycle_count;

    cnn_accelerator_top #(.DATA_WIDTH(DATA_WIDTH),.WEIGHT_WIDTH(WEIGHT_WIDTH),.ACC_WIDTH(ACC_WIDTH),
        .OFMAP_WIDTH(OFMAP_WIDTH),.KERNEL_SIZE(KERNEL_SIZE),.PAD(PAD),.STRIDE(STRIDE),
        .IMG_H(IMG_H),.IMG_W(IMG_W),.IN_CH(IN_CH),.OUT_CH(OUT_CH)) uut (
        .clk(clk),.rst_n(rst_n),.start(start),.busy(busy),.done(done),
        .ifmap_wr_en(ifmap_wr_en),.ifmap_wr_addr(ifmap_wr_addr),.ifmap_wr_data(ifmap_wr_data),
        .weight_wr_en(weight_wr_en),.weight_wr_addr(weight_wr_addr),.weight_wr_data(weight_wr_data),
        .bias_wr_en(bias_wr_en),.bias_wr_addr(bias_wr_addr),.bias_wr_data(bias_wr_data),
        .pooled_rd_addr(pooled_rd_addr),.pooled_rd_data(pooled_rd_data),.cycle_count(cycle_count));

    initial clk=0; always #5 clk=~clk;

    reg [8*256-1:0] ifmap_file, output_file, results_file;

    initial begin
        if (!$value$plusargs("IFMAP_FILE=%s", ifmap_file))     ifmap_file   = "ifmap.hex";
        if (!$value$plusargs("OUTPUT_FILE=%s", output_file))   output_file  = "output.hex";
        if (!$value$plusargs("RESULTS_FILE=%s", results_file)) results_file = "results.txt";

        $readmemh(ifmap_file,    uut.ifmap_mem);
        $readmemh("weights.hex", uut.weight_mem);
        $readmemh("bias.hex",    uut.bias_mem);

        rst_n=0; start=0; repeat(4) @(posedge clk); rst_n=1; repeat(2) @(posedge clk);
        @(posedge clk); start=1; @(posedge clk); start=0;
        wait(done==1); @(posedge clk);

        $writememh(output_file, uut.pooled_mem);

        begin : write_results
            integer fp;
            fp = $fopen(results_file, "w");
            $fdisplay(fp, "cycles=%0d", cycle_count);
            $fclose(fp);
        end

        $display("[TB] Done. cycles=%0d. Wrote %0s and %0s.", cycle_count, output_file, results_file);
        $finish;
    end

    initial begin #5_000_000; $display("[TB] TIMEOUT"); $finish; end
    initial begin
        $dumpfile("dump.vcd");
        $dumpvars(1, uut);
    end
endmodule