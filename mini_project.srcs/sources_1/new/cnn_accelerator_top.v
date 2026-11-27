`timescale 1ns/1ps
module cnn_accelerator_top #(
    parameter DATA_WIDTH    = 8,
    parameter WEIGHT_WIDTH  = 8,
    parameter ACC_WIDTH     = 32,
    parameter OFMAP_WIDTH   = 16,
    parameter KERNEL_SIZE   = 3,
    parameter PAD           = 1,
    parameter STRIDE        = 1,
    parameter IMG_H         = 6,
    parameter IMG_W         = 6,
    parameter IN_CH         = 1,
    parameter OUT_CH        = 1,

    parameter IFMAP_DEPTH   = IMG_H*IMG_W*IN_CH,
    parameter WEIGHT_DEPTH  = OUT_CH*IN_CH*KERNEL_SIZE*KERNEL_SIZE,
    parameter BIAS_DEPTH    = OUT_CH,
    parameter OFMAP_DEPTH   = IMG_H*IMG_W*OUT_CH,
    parameter POOLED_DEPTH  = (IMG_H/2)*(IMG_W/2)*OUT_CH,

    parameter IFMAP_ADDR_W  = (IFMAP_DEPTH  <= 1) ? 1 : $clog2(IFMAP_DEPTH),
    parameter WEIGHT_ADDR_W = (WEIGHT_DEPTH <= 1) ? 1 : $clog2(WEIGHT_DEPTH),
    parameter BIAS_ADDR_W   = (BIAS_DEPTH   <= 1) ? 1 : $clog2(BIAS_DEPTH),
    parameter POOLED_ADDR_W = (POOLED_DEPTH <= 1) ? 1 : $clog2(POOLED_DEPTH)
) (
    input  wire clk,
    input  wire rst_n,
    input  wire start,
    output reg  busy,
    output reg  done,

    input  wire                             ifmap_wr_en,
    input  wire [IFMAP_ADDR_W-1:0]          ifmap_wr_addr,
    input  wire [DATA_WIDTH-1:0]            ifmap_wr_data,

    input  wire                             weight_wr_en,
    input  wire [WEIGHT_ADDR_W-1:0]         weight_wr_addr,
    input  wire signed [WEIGHT_WIDTH-1:0]   weight_wr_data,

    input  wire                             bias_wr_en,
    input  wire [BIAS_ADDR_W-1:0]           bias_wr_addr,
    input  wire signed [ACC_WIDTH-1:0]      bias_wr_data,

    input  wire [POOLED_ADDR_W-1:0]         pooled_rd_addr,
    output wire [OFMAP_WIDTH-1:0]           pooled_rd_data,

    output reg  [31:0]                      cycle_count
);

    localparam OUT_H  = IMG_H;
    localparam OUT_W  = IMG_W;
    localparam POOL_H = IMG_H/2;
    localparam POOL_W = IMG_W/2;

    reg [DATA_WIDTH-1:0]          ifmap_mem  [0:IFMAP_DEPTH-1];
    reg signed [WEIGHT_WIDTH-1:0] weight_mem [0:WEIGHT_DEPTH-1];
    reg signed [ACC_WIDTH-1:0]    bias_mem   [0:BIAS_DEPTH-1];
    reg [OFMAP_WIDTH-1:0]         ofmap_mem  [0:OFMAP_DEPTH-1];
    reg [OFMAP_WIDTH-1:0]         pooled_mem [0:POOLED_DEPTH-1];

    always @(posedge clk) if (ifmap_wr_en)  ifmap_mem[ifmap_wr_addr]   <= ifmap_wr_data;
    always @(posedge clk) if (weight_wr_en) weight_mem[weight_wr_addr] <= weight_wr_data;
    always @(posedge clk) if (bias_wr_en)   bias_mem[bias_wr_addr]     <= bias_wr_data;

    assign pooled_rd_data = pooled_mem[pooled_rd_addr];

    localparam S_IDLE=2'd0, S_CONV=2'd1, S_POOL=2'd2, S_DONE=2'd3;
    reg [1:0] state;
    integer orow, ocol, prow, pcol;

    function [OFMAP_WIDTH-1:0] relu_clip;
        input signed [ACC_WIDTH-1:0] val;
        reg [ACC_WIDTH-1:0] maxv;
        begin
            maxv = {OFMAP_WIDTH{1'b1}};
            if (val < 0)
                relu_clip = {OFMAP_WIDTH{1'b0}};
            else if (val > $signed({1'b0,maxv}))
                relu_clip = {OFMAP_WIDTH{1'b1}};
            else
                relu_clip = val[OFMAP_WIDTH-1:0];
        end
    endfunction

    // ---- parallel conv MAC array (fully combinational) ----
    reg signed [ACC_WIDTH-1:0] conv_sum [0:OUT_CH-1];
    integer c_oc, c_ic, c_kr, c_kc, c_irow, c_icol, c_iaddr, c_waddr;
    reg c_valid;
    reg signed [WEIGHT_WIDTH-1:0] c_weight;
    reg signed [ACC_WIDTH-1:0]    c_term;   // <-- explicit signed term, no ternary type mixing

    always @(*) begin
        for (c_oc = 0; c_oc < OUT_CH; c_oc = c_oc + 1) begin
            conv_sum[c_oc] = bias_mem[c_oc];
            for (c_ic = 0; c_ic < IN_CH; c_ic = c_ic + 1)
              for (c_kr = 0; c_kr < KERNEL_SIZE; c_kr = c_kr + 1)
                for (c_kc = 0; c_kc < KERNEL_SIZE; c_kc = c_kc + 1) begin
                    c_irow  = orow*STRIDE - PAD + c_kr;
                    c_icol  = ocol*STRIDE - PAD + c_kc;
                    c_valid = (c_irow>=0)&&(c_irow<IMG_H)&&(c_icol>=0)&&(c_icol<IMG_W);
                    c_waddr = ((c_oc*IN_CH+c_ic)*KERNEL_SIZE+c_kr)*KERNEL_SIZE+c_kc;
                    c_weight = weight_mem[c_waddr];

                    // Explicit if/else STATEMENT -- avoids Verilog's
                    // signed/unsigned coercion rule for the ?: operator.
                    if (c_valid) begin
                        c_iaddr = (c_irow*IMG_W+c_icol)*IN_CH+c_ic;
                        c_term  = $signed({1'b0, ifmap_mem[c_iaddr]}) * c_weight;
                    end else begin
                        c_term  = {ACC_WIDTH{1'b0}};
                    end

                    conv_sum[c_oc] = conv_sum[c_oc] + c_term;
                end
        end
    end

    // ---- parallel max-pool array (fully combinational) ----
    reg [OFMAP_WIDTH-1:0] pool_max [0:OUT_CH-1];
    integer p_oc, p_a0, p_a1, p_a2, p_a3;
    reg [OFMAP_WIDTH-1:0] p_v0, p_v1, p_v2, p_v3, p_m01, p_m23;
    always @(*) begin
        for (p_oc = 0; p_oc < OUT_CH; p_oc = p_oc + 1) begin
            p_a0 = ((2*prow  )*OUT_W + 2*pcol  )*OUT_CH + p_oc;
            p_a1 = ((2*prow  )*OUT_W + 2*pcol+1)*OUT_CH + p_oc;
            p_a2 = ((2*prow+1)*OUT_W + 2*pcol  )*OUT_CH + p_oc;
            p_a3 = ((2*prow+1)*OUT_W + 2*pcol+1)*OUT_CH + p_oc;
            p_v0=ofmap_mem[p_a0]; p_v1=ofmap_mem[p_a1]; p_v2=ofmap_mem[p_a2]; p_v3=ofmap_mem[p_a3];
            p_m01=(p_v0>p_v1)?p_v0:p_v1; p_m23=(p_v2>p_v3)?p_v2:p_v3;
            pool_max[p_oc] = (p_m01>p_m23)?p_m01:p_m23;
        end
    end

    integer s_oc;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state<=S_IDLE; busy<=0; done<=0; orow<=0; ocol<=0; prow<=0; pcol<=0; cycle_count<=0;
        end else begin
            if (busy) cycle_count <= cycle_count + 1;
            case (state)
                S_IDLE: begin
                    done <= 0;
                    if (start) begin busy<=1; orow<=0; ocol<=0; cycle_count<=0; state<=S_CONV; end
                end
                S_CONV: begin
                    for (s_oc=0; s_oc<OUT_CH; s_oc=s_oc+1)
                        ofmap_mem[(orow*OUT_W+ocol)*OUT_CH+s_oc] <= relu_clip(conv_sum[s_oc]);
                    if (ocol==OUT_W-1) begin
                        ocol<=0;
                        if (orow==OUT_H-1) begin orow<=0; prow<=0; pcol<=0; state<=S_POOL; end
                        else orow<=orow+1;
                    end else ocol<=ocol+1;
                end
                S_POOL: begin
                    for (s_oc=0; s_oc<OUT_CH; s_oc=s_oc+1)
                        pooled_mem[(prow*POOL_W+pcol)*OUT_CH+s_oc] <= pool_max[s_oc];
                    if (pcol==POOL_W-1) begin
                        pcol<=0;
                        if (prow==POOL_H-1) begin prow<=0; state<=S_DONE; end
                        else prow<=prow+1;
                    end else pcol<=pcol+1;
                end
                S_DONE: begin busy<=0; done<=1; state<=S_IDLE; end
                default: state<=S_IDLE;
            endcase
        end
    end
endmodule