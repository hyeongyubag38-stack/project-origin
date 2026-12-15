// ORIGIN HYB-01: adapted with permission from project-origin-v1.2,
// origin_scheduler_v12.v ALIGNED=1 path. Standalone experimental module.
// Input pairs must have equal valid bits and common A; ports 10/11 inactive.
module origin_hyb_aligned(
 input wire clk,reset,fast_enable,
 input wire [11:0] in_valid,input wire [383:0] in_data,
 output wire [11:0] in_ready,input wire issue_ready,
 output wire issue_valid,output reg [9:0] task_valid,
 output reg [319:0] tasks,output wire [127:0] operands,
 output wire [3:0] packed_mode,output reg [4:0] count,
 output wire contract_error);
 wire advance=!issue_valid || issue_ready;
 assign issue_valid=!reset && |task_valid;
 wire [4:0] bad;
 genvar i;
 generate for(i=0;i<5;i=i+1) begin:g_check
 assign bad[i]=(in_valid[2*i]!=in_valid[2*i+1]) ||
 (in_valid[2*i] && in_data[64*i+8+:8]!=in_data[64*i+40+:8]);
 end endgenerate
 assign contract_error=!reset && ((|bad)||(|in_valid[11:10]));
 assign in_ready={2'b00,{10{advance&&!reset&&!contract_error}}};
 always @(posedge clk) begin
 if(reset) begin task_valid<=0;tasks<=0;end
 else if(advance) begin
 task_valid<=contract_error?10'b0:in_valid[9:0];
 tasks<=contract_error?320'b0:in_data[319:0];
 end end
 generate for(i=0;i<4;i=i+1) begin:g_pack
 assign packed_mode[i]=task_valid[2*i+1];
 assign operands[24*i+:24]={tasks[64*i+32+:8],tasks[64*i+:8],tasks[64*i+8+:8]};
 end
 for(i=0;i<2;i=i+1) begin:g_single
 assign operands[96+16*i+:16]={tasks[256+32*i+:8],tasks[264+32*i+:8]};
 end endgenerate
 integer k;
 always @* begin count=0;for(k=0;k<10;k=k+1) count=count+task_valid[k];end
endmodule
