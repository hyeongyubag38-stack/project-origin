module origin_hca_tagged_opt #(parameter DEST=16, DW=$clog2(DEST))(
 input clk,reset,clear,input batch_valid,output batch_ready,
 input [9:0] task_valid,input [319:0] tasks,input [127:0] operands,input [3:0] packed_mode,
 output reg [DEST*32-1:0] sums);
 function signed [15:0] booth(input signed [15:0] x,input [2:0] code);
 begin case(code)
 1,2: booth=x;
 3: booth=x<<<1;
 4: booth=-(x<<<1);
 5,6: booth=-x;
 default: booth=0;
 endcase end
 endfunction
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
 wire signed [15:0] ax=a;
 wire signed [15:0] p0=booth(ax,{b[1:0],1'b0});
 wire signed [15:0] p1=booth(ax,b[3:1])<<<2;
 wire signed [15:0] p2=booth(ax,b[5:3])<<<4;
 wire signed [15:0] p3=booth(ax,b[7:5])<<<6;
 wire [15:0] s0=p0^p1^p2, c0=((p0&p1)|(p0&p2)|(p1&p2))<<1;
 wire [15:0] s1=s0^c0^p3, c1=((s0&c0)|(s0&p3)|(c0&p3))<<1;
 wire signed [15:0] p=s1+c1;
 assign products[128+g*16+:16]=p;
 end endgenerate
 assign batch_ready=!reset&&!clear;
 // Static destination decode and balanced 20-bit reduction.
 generate for(genvar d=0;d<DEST;d=d+1) begin: bank
 wire signed [19:0] term[0:15];
 for(genvar i=0;i<16;i=i+1) begin: decode
 if(i<10) assign term[i]=(task_valid[i] && tasks[i*32+16+:DW]==d)?$signed(products[i*16+:16]):20'sd0;
 else assign term[i]=20'sd0;
 end
 wire signed [19:0] pair[0:7],quad[0:3],oct[0:1];
 for(genvar i=0;i<8;i=i+1) assign pair[i]=term[2*i]+term[2*i+1];
 for(genvar i=0;i<4;i=i+1) assign quad[i]=pair[2*i]+pair[2*i+1];
 for(genvar i=0;i<2;i=i+1) assign oct[i]=quad[2*i]+quad[2*i+1];
 wire signed [19:0] delta=oct[0]+oct[1];
 always @(posedge clk) if(reset||clear) sums[d*32+:32]<=0;
 else if(batch_valid&&batch_ready) sums[d*32+:32]<=$signed(sums[d*32+:32])+delta;
 end endgenerate
endmodule
module origin_hca_system_opt #(parameter DEPTH=16,DEST=16,AW=$clog2(DEPTH))(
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
 origin_hca_tagged_opt #(.DEST(DEST)) compute(clk,reset,clearing&&drained,issue_valid,issue_ready,tv,tasks,operands,packed_mode,sums);
endmodule
