module origin_scheduler_distributed #(parameter LOCAL_DEPTH=8)(
 input wire clk,reset,fast_enable,input wire [11:0] in_valid,input wire [383:0] in_data,
 output wire [11:0] in_ready,input wire issue_ready,output wire issue_valid,
 output wire [9:0] task_valid,output wire [319:0] tasks,output wire [127:0] operands,
 output wire [3:0] packed_mode,output wire idle);
 wire [1:0] v;wire [19:0] tv;wire [639:0] td;wire [255:0] op;wire [7:0] pm;
 wire [2*($clog2(LOCAL_DEPTH)+1)-1:0] counts;
 reg turn,locked,held;
 wire select_bank=locked?held:(v[turn]?turn:!turn);
 assign issue_valid=!reset&&v[select_bank];
 assign task_valid=tv[select_bank*10+:10];
 assign tasks=td[select_bank*320+:320];
 assign operands=op[select_bank*128+:128];
 assign packed_mode=pm[select_bank*4+:4];
 assign idle=!(|v)&&!(|counts);
 always @(posedge clk)if(reset)begin turn<=0;locked<=0;held<=0;end
 else if(issue_valid)begin
 if(issue_ready)begin turn<=!select_bank;locked<=0;end
 else begin locked<=1;held<=select_bank;end
 end
 genvar b;
 generate for(b=0;b<2;b=b+1)begin:g
 origin_scheduler_prefix #(.DEPTH(LOCAL_DEPTH),.IN(6)) local_sched(
 clk,reset,fast_enable,in_valid[b*6+:6],in_data[b*192+:192],in_ready[b*6+:6],
 issue_ready&&issue_valid&&(select_bank==b),v[b],tv[b*10+:10],td[b*320+:320],
 op[b*128+:128],pm[b*4+:4],counts[b*($clog2(LOCAL_DEPTH)+1)+:($clog2(LOCAL_DEPTH)+1)]);
 end endgenerate
endmodule
