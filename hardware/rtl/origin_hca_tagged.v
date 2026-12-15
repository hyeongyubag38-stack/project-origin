module origin_hca_tagged #(parameter DEST=16, DW=$clog2(DEST))(
 input clk,reset,clear,input batch_valid,output batch_ready,
 input [9:0] task_valid,input [319:0] tasks,input [127:0] operands,input [3:0] packed_mode,
 output reg [DEST*32-1:0] sums);
 wire [159:0] products;
 genvar g;
 generate for(g=0;g<4;g=g+1) begin: dsp
 wire signed [7:0] a=operands[g*24+:8], b=operands[g*24+8+:8], c=packed_mode[g]?$signed(operands[g*24+16+:8]):8'sd0;
 wire signed [24:0] bx=b,cx=c;
 wire signed [24:0] packed_b=bx+(cx<<<16);
 wire signed [32:0] p=a*packed_b;
 wire signed [15:0] lo=p[15:0];
 wire signed [16:0] hi=$signed(p[32:16])+$signed({16'b0,lo[15]});
 assign products[g*32+:16]=lo;
 assign products[g*32+16+:16]=hi;
 end
 for(g=0;g<2;g=g+1) begin: lut_lane
 wire signed [7:0] a=operands[96+g*16+:8], b=operands[104+g*16+:8];
 (* use_dsp="no" *) wire signed [15:0] p;
 assign p=a*b;
 assign products[128+g*16+:16]=p;
 end endgenerate
 assign batch_ready=!reset&&!clear;
 reg [DEST*32-1:0] next_sums;
 integer i,d;
 always @* begin
 next_sums=sums;d=0;
 for(i=0;i<10;i=i+1) if(task_valid[i]) begin
 d=tasks[i*32+16+:DW];
 next_sums[d*32+:32]=$signed(next_sums[d*32+:32])+$signed(products[i*16+:16]);
 end
 end
 always @(posedge clk) if(reset||clear) sums<=0; else if(batch_valid&&batch_ready) sums<=next_sums;
endmodule
module origin_hca_system #(parameter DEPTH=16,DEST=16,AW=$clog2(DEPTH))(
 input clk,reset,fast_enable,clear,input [11:0] in_valid,input [383:0] in_data,
 output [11:0] in_ready,output [DEST*32-1:0] sums,output idle);
 wire issue_valid,issue_ready;
 wire [9:0] tv;
 wire [319:0] tasks;
 wire [127:0] operands;
 wire [3:0] packed_mode;
 wire [AW:0] count;
 wire [11:0] ready_internal;
 reg clear_pending;
 wire drained=(count==0)&&!issue_valid;
 wire clearing=clear||clear_pending;
 wire block_input=reset||clearing;
 always @(posedge clk) if(reset) clear_pending<=0; else clear_pending<=clearing&&!drained;
 assign idle=drained&&!block_input;
 assign in_ready=block_input?12'b0:ready_internal;
 origin_scheduler_v053d6 #(.DEPTH(DEPTH)) scheduler(clk,reset,fast_enable,block_input?12'b0:in_valid,in_data,ready_internal,issue_ready,issue_valid,tv,tasks,operands,packed_mode,count);
 origin_hca_tagged #(.DEST(DEST)) compute(clk,reset,clearing&&drained,issue_valid,issue_ready,tv,tasks,operands,packed_mode,sums);
endmodule
