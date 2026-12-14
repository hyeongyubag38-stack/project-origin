module origin_scheduler_v053d6 #(parameter DEPTH=16, AW=$clog2(DEPTH), IN=12)(
 input wire clk,reset,fast_enable,
 input wire [IN-1:0] in_valid,
 input wire [IN*32-1:0] in_data,
 output wire [IN-1:0] in_ready,
 input wire issue_ready,
 output wire issue_valid,
 output reg [9:0] task_valid,
 output reg [319:0] tasks,
 output reg [127:0] operands,
 output reg [3:0] packed_mode,
 output wire [AW:0] count
);
 wire [DEPTH-1:0] valid,retired,reserved;
 wire [DEPTH*32-1:0] data;
 wire [DEPTH*AW-1:0] order;
 wire [IN*AW-1:0] alloc;
 wire [256*DEPTH-1:0] bitmap;
 wire [DEPTH*8-1:0] aa,bb;
 wire [9:0] selected;
 wire [10*AW-1:0] slots;
 wire [7:0] paths;
 reg pending;
 reg [DEPTH-1:0] held_mask;
 wire [DEPTH-1:0] retire=(pending && issue_ready && !reset)?held_mask:{DEPTH{1'b0}};
 assign issue_valid=pending && !reset;
 origin_multi_queue_v053d5 #(.DEPTH(DEPTH),.IN(IN)) q(clk,reset,in_valid,in_data,in_ready,alloc,retire,retired,valid,data,order,count);
 origin_multi_index_v053d2 #(.DEPTH(DEPTH),.IN(IN)) idx(clk,reset,retired,in_valid&in_ready,alloc,in_data,bitmap);
 genvar g;
 generate for(g=0;g<DEPTH;g=g+1) begin: unpack
 assign aa[g*8+:8]=data[g*32+8+:8];
 assign bb[g*8+:8]=data[g*32+:8];
 end endgenerate
 origin_hybrid_v053d3 #(.DEPTH(DEPTH)) match(order,count,valid & ~(pending ? held_mask : {DEPTH{1'b0}}),aa,bb,bitmap,fast_enable,selected,slots,reserved,paths);
 reg [319:0] next_tasks;
 reg [127:0] next_operands;
 reg [3:0] next_packed;
 integer i;
 reg [7:0] a,b,c,d,x,y,z;
 always @* begin
   next_tasks=0; next_operands=0; next_packed=0;
   a=0;b=0;c=0;d=0;x=0;y=0;z=0;
   for(i=0;i<10;i=i+1)
     if(selected[i]) next_tasks[i*32+:32]=data[slots[i*AW+:AW]*32+:32];
   for(i=0;i<4;i=i+1) begin
     a=next_tasks[(2*i)*32+8+:8]; b=next_tasks[(2*i)*32+:8];
     c=next_tasks[(2*i+1)*32+8+:8]; d=next_tasks[(2*i+1)*32+:8];
     x=a;y=b;z=0;
     if(selected[2*i+1]) begin
       next_packed[i]=1;
       if(a==c) z=d;
       else if(a==d) z=c;
       else if(b==c) begin x=b;y=a;z=d;end
       else begin x=b;y=a;z=c;end
     end
     next_operands[i*24+:24]={z,y,x};
   end
   for(i=0;i<2;i=i+1)
     next_operands[96+i*16+:16]={next_tasks[(8+i)*32+:8],next_tasks[(8+i)*32+8+:8]};
 end
 always @(posedge clk) begin
   if(reset) begin pending<=0;held_mask<=0;task_valid<=0;tasks<=0;operands<=0;packed_mode<=0;end
   else if(!pending || issue_ready) begin
     pending<=|selected;
     if(|selected) begin held_mask<=reserved;task_valid<=selected;tasks<=next_tasks;operands<=next_operands;packed_mode<=next_packed;end
   end
 end
endmodule
