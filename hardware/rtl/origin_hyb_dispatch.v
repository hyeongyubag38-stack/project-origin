// HYB-05 automatic batch routing; drain before switching.
// Source must hold each unaccepted valid task until its ready handshake.
module origin_hyb_dispatch #(parameter DEPTH=16, AW=$clog2(DEPTH))(
 input wire clk,reset,fast_enable,input wire [11:0] in_valid,
 input wire [383:0] in_data,output wire [11:0] in_ready,
 input wire issue_ready,output wire issue_valid,output wire [9:0] task_valid,
 output wire [319:0] tasks,output wire [127:0] operands,
 output wire [3:0] packed_mode,output wire idle,output wire aligned_path);
 wire [4:0] bad;
 genvar i;
 generate for(i=0;i<5;i=i+1)begin:g
 assign bad[i]=(in_valid[2*i]!=in_valid[2*i+1])||
 (in_valid[2*i]&&in_data[64*i+8+:8]!=in_data[64*i+40+:8]);
 end endgenerate
 wire want_aligned=!(|bad)&&!(|in_valid[11:10]);
 wire av,dv;wire [11:0] ar,dr;wire [9:0] at,dt;
 wire [319:0] ad,dd;wire [127:0] ao,doo;wire [3:0] ap,dp;
 wire [AW:0] dc;wire [4:0] ac;wire err;
 assign idle=!av&&!dv&&(dc==0);
 reg mode;
 wire route=idle?want_aligned:mode;
 wire allow=!reset&&(route==want_aligned);
 assign aligned_path=route;
 assign in_ready=allow?(route?ar:dr):12'b0;
 assign issue_valid=mode?av:dv;
 assign task_valid=mode?at:dt;
 assign tasks=mode?ad:dd;
 assign operands=mode?ao:doo;
 assign packed_mode=mode?ap:dp;
 always @(posedge clk)if(reset)mode<=0;else if(idle&&(|(in_valid&in_ready)))mode<=route;
 origin_hyb_aligned a(clk,reset,fast_enable,allow&&route?in_valid:12'b0,in_data,ar,issue_ready&&mode,av,at,ad,ao,ap,ac,err);
 origin_scheduler_prefix #(.DEPTH(DEPTH)) d(clk,reset,fast_enable,allow&&!route?in_valid:12'b0,in_data,dr,issue_ready&&!mode,dv,dt,dd,doo,dp,dc);
endmodule
