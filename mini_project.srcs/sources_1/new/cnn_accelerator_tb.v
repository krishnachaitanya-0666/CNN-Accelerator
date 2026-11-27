`timescale 1ns/1ps
module cnn_accelerator_tb;
    localparam DATA_WIDTH=8, WEIGHT_WIDTH=8, ACC_WIDTH=32, OFMAP_WIDTH=16;
    localparam KERNEL_SIZE=3, PAD=1, STRIDE=1, IMG_H=6, IMG_W=6, IN_CH=1, OUT_CH=1;
    localparam POOL_H=IMG_H/2, POOL_W=IMG_W/2;
    localparam IFMAP_DEPTH=IMG_H*IMG_W*IN_CH, WEIGHT_DEPTH=OUT_CH*IN_CH*KERNEL_SIZE*KERNEL_SIZE;
    localparam POOLED_DEPTH=POOL_H*POOL_W*OUT_CH;
    localparam IFMAP_ADDR_W=(IFMAP_DEPTH<=1)?1:$clog2(IFMAP_DEPTH);
    localparam WEIGHT_ADDR_W=(WEIGHT_DEPTH<=1)?1:$clog2(WEIGHT_DEPTH);
    localparam BIAS_ADDR_W=1;
    localparam POOLED_ADDR_W=(POOLED_DEPTH<=1)?1:$clog2(POOLED_DEPTH);

    reg clk, rst_n, start;
    wire busy, done;
    reg ifmap_wr_en; reg [IFMAP_ADDR_W-1:0] ifmap_wr_addr; reg [DATA_WIDTH-1:0] ifmap_wr_data;
    reg weight_wr_en; reg [WEIGHT_ADDR_W-1:0] weight_wr_addr; reg signed [WEIGHT_WIDTH-1:0] weight_wr_data;
    reg bias_wr_en; reg [BIAS_ADDR_W-1:0] bias_wr_addr; reg signed [ACC_WIDTH-1:0] bias_wr_data;
    reg [POOLED_ADDR_W-1:0] pooled_rd_addr; wire [OFMAP_WIDTH-1:0] pooled_rd_data;
    wire [31:0] cycle_count;
    integer errors, checks;

    cnn_accelerator_top #(.DATA_WIDTH(DATA_WIDTH),.WEIGHT_WIDTH(WEIGHT_WIDTH),.ACC_WIDTH(ACC_WIDTH),
        .OFMAP_WIDTH(OFMAP_WIDTH),.KERNEL_SIZE(KERNEL_SIZE),.PAD(PAD),.STRIDE(STRIDE),
        .IMG_H(IMG_H),.IMG_W(IMG_W),.IN_CH(IN_CH),.OUT_CH(OUT_CH)) dut (
        .clk(clk),.rst_n(rst_n),.start(start),.busy(busy),.done(done),
        .ifmap_wr_en(ifmap_wr_en),.ifmap_wr_addr(ifmap_wr_addr),.ifmap_wr_data(ifmap_wr_data),
        .weight_wr_en(weight_wr_en),.weight_wr_addr(weight_wr_addr),.weight_wr_data(weight_wr_data),
        .bias_wr_en(bias_wr_en),.bias_wr_addr(bias_wr_addr),.bias_wr_data(bias_wr_data),
        .pooled_rd_addr(pooled_rd_addr),.pooled_rd_data(pooled_rd_data),.cycle_count(cycle_count));

    initial clk=0; always #5 clk=~clk;

    reg [DATA_WIDTH-1:0] gold_ifmap[0:IMG_H-1][0:IMG_W-1][0:IN_CH-1];
    reg signed [WEIGHT_WIDTH-1:0] gold_weight[0:OUT_CH-1][0:IN_CH-1][0:KERNEL_SIZE-1][0:KERNEL_SIZE-1];
    reg signed [ACC_WIDTH-1:0] gold_bias[0:OUT_CH-1];
    reg [OFMAP_WIDTH-1:0] gold_conv[0:IMG_H-1][0:IMG_W-1][0:OUT_CH-1];
    reg [OFMAP_WIDTH-1:0] gold_pool[0:POOL_H-1][0:POOL_W-1][0:OUT_CH-1];

    task do_reset;
        begin
            rst_n=0; start=0; ifmap_wr_en=0; weight_wr_en=0; bias_wr_en=0; pooled_rd_addr=0;
            repeat(4) @(posedge clk); rst_n=1; repeat(2) @(posedge clk);
        end
    endtask

    task load_stimulus;
        integer r,c,ic,oc,kr,kc,addr;
        begin
            for (r=0;r<IMG_H;r=r+1) for (c=0;c<IMG_W;c=c+1) for (ic=0;ic<IN_CH;ic=ic+1) begin
                gold_ifmap[r][c][ic]=((r*IMG_W+c+ic)%16)+1;
                addr=(r*IMG_W+c)*IN_CH+ic;
                @(posedge clk); ifmap_wr_en=1; ifmap_wr_addr=addr; ifmap_wr_data=gold_ifmap[r][c][ic];
            end
            @(posedge clk); ifmap_wr_en=0;
            for (oc=0;oc<OUT_CH;oc=oc+1) for (ic=0;ic<IN_CH;ic=ic+1) begin
                gold_weight[oc][ic][0][0]=-1; gold_weight[oc][ic][0][1]=0; gold_weight[oc][ic][0][2]=1;
                gold_weight[oc][ic][1][0]=-2; gold_weight[oc][ic][1][1]=0; gold_weight[oc][ic][1][2]=2;
                gold_weight[oc][ic][2][0]=-1; gold_weight[oc][ic][2][1]=0; gold_weight[oc][ic][2][2]=1;
                for (kr=0;kr<KERNEL_SIZE;kr=kr+1) for (kc=0;kc<KERNEL_SIZE;kc=kc+1) begin
                    addr=((oc*IN_CH+ic)*KERNEL_SIZE+kr)*KERNEL_SIZE+kc;
                    @(posedge clk); weight_wr_en=1; weight_wr_addr=addr; weight_wr_data=gold_weight[oc][ic][kr][kc];
                end
            end
            @(posedge clk); weight_wr_en=0;
            for (oc=0;oc<OUT_CH;oc=oc+1) begin
                gold_bias[oc]=oc*3+2;
                @(posedge clk); bias_wr_en=1; bias_wr_addr=oc; bias_wr_data=gold_bias[oc];
            end
            @(posedge clk); bias_wr_en=0;
        end
    endtask

task run_dut;
    integer timeout_count;
    begin
        @(posedge clk); start = 1'b1;
        @(posedge clk); start = 1'b0;

        timeout_count = 0;
        while (done !== 1'b1 && timeout_count < 200000) begin
            @(posedge clk);
            timeout_count = timeout_count + 1;
        end

        if (done !== 1'b1)
            $display("[TB] ERROR: TIMEOUT waiting for done");

        @(posedge clk);
    end
endtask

    task compute_golden;
        integer orow,ocol,oc,ic,kr,kc,irow,icol,prow,pcol;
        reg signed [ACC_WIDTH-1:0] acc, prod;
        reg [OFMAP_WIDTH-1:0] v0,v1,v2,v3,m01,m23;
        begin
            for (orow=0;orow<IMG_H;orow=orow+1) for (ocol=0;ocol<IMG_W;ocol=ocol+1) for (oc=0;oc<OUT_CH;oc=oc+1) begin
                acc=gold_bias[oc];
                for (ic=0;ic<IN_CH;ic=ic+1) for (kr=0;kr<KERNEL_SIZE;kr=kr+1) for (kc=0;kc<KERNEL_SIZE;kc=kc+1) begin
                    irow=orow*STRIDE-PAD+kr; icol=ocol*STRIDE-PAD+kc;
                    if (irow>=0&&irow<IMG_H&&icol>=0&&icol<IMG_W)
                        prod=$signed({1'b0,gold_ifmap[irow][icol][ic]})*gold_weight[oc][ic][kr][kc];
                    else prod=0;
                    acc=acc+prod;
                end
                if (acc<0) gold_conv[orow][ocol][oc]={OFMAP_WIDTH{1'b0}};
                else if (acc>{{(ACC_WIDTH-OFMAP_WIDTH){1'b0}},{OFMAP_WIDTH{1'b1}}}) gold_conv[orow][ocol][oc]={OFMAP_WIDTH{1'b1}};
                else gold_conv[orow][ocol][oc]=acc[OFMAP_WIDTH-1:0];
            end
            for (prow=0;prow<POOL_H;prow=prow+1) for (pcol=0;pcol<POOL_W;pcol=pcol+1) for (oc=0;oc<OUT_CH;oc=oc+1) begin
                v0=gold_conv[2*prow][2*pcol][oc]; v1=gold_conv[2*prow][2*pcol+1][oc];
                v2=gold_conv[2*prow+1][2*pcol][oc]; v3=gold_conv[2*prow+1][2*pcol+1][oc];
                m01=(v0>v1)?v0:v1; m23=(v2>v3)?v2:v3;
                gold_pool[prow][pcol][oc]=(m01>m23)?m01:m23;
            end
        end
    endtask

    task check_results;
        integer prow,pcol,oc,addr; reg [OFMAP_WIDTH-1:0] expected, actual;
        begin
            for (prow=0;prow<POOL_H;prow=prow+1) for (pcol=0;pcol<POOL_W;pcol=pcol+1) for (oc=0;oc<OUT_CH;oc=oc+1) begin
                addr=(prow*POOL_W+pcol)*OUT_CH+oc; pooled_rd_addr=addr; #1;
                expected=gold_pool[prow][pcol][oc]; actual=pooled_rd_data; checks=checks+1;
                if (actual!==expected) begin errors=errors+1;
                    $display("[TB] FAIL (%0d,%0d,ch%0d) exp=%0d act=%0d",prow,pcol,oc,expected,actual);
                end else $display("[TB] PASS (%0d,%0d,ch%0d) val=%0d",prow,pcol,oc,actual);
            end
        end
    endtask

    initial begin
        errors=0; checks=0;
        do_reset; load_stimulus; compute_golden; run_dut; check_results;
        $display("cycle_count = %0d", cycle_count);
        if (errors==0) $display("[TB] *** ALL %0d CHECKS PASSED ***", checks);
        else $display("[TB] *** %0d / %0d FAILED ***", errors, checks);
        $finish;
    end
endmodule