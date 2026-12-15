// HYB-02: adapted with permission from friend project-origin-v1.2
// origin_hca_reduce_v12.v arbitrary destination reduction.
// Products enter at edge N, sums update at N+2. Clear flushes pipeline.
module origin_hyb_reduce(input wire clk,reset,clear,issue_valid,
input wire [9:0] task_valid,input wire [319:0] tasks,
input wire [159:0] products,output wire [511:0] result,output wire busy);
reg [159:0] pq;reg [39:0] dq;reg [9:0] vq;reg sv;
assign busy=|vq || sv;
genvar l,j,d;
always @(posedge clk) begin
 if(reset||clear)begin vq<=0;sv<=0;end
 else begin vq<=issue_valid?task_valid:0;sv<=|vq;end
 pq<=products;
end
generate for(l=0;l<10;l=l+1)begin:g_dest
 always @(posedge clk)dq[4*l+:4]<=tasks[32*l+16+:4];
end endgenerate
localparam FOLD_WIDTH=16+$clog2(5);
wire [10*FOLD_WIDTH-1:0] folded;wire [159:0] targets;
generate for(l=0;l<10;l=l+1)begin:g_fold
 localparam BASE=l<5?0:5;
 wire [4:0] same;wire signed [15:0] term[0:4];
 for(j=0;j<5;j=j+1)begin:g_member
 assign same[j]=vq[BASE+j]&&(dq[4*(BASE+j)+:4]==dq[4*l+:4]);
 if(BASE+j<l)assign term[j]=0;
 else if(BASE+j==l)assign term[j]=pq[16*l+:16];
 else assign term[j]=same[j]?pq[16*(BASE+j)+:16]:16'b0;
 end
 localparam [4:0] EARLIER=(1<<(l-BASE))-1;
 reg signed [FOLD_WIDTH-1:0] subtotal;reg [15:0] target;
 always @(posedge clk)begin
 subtotal<=term[0]+term[1]+term[2]+term[3]+term[4];
 target<=vq[l]&&!(|(same&EARLIER))?(16'b1<<dq[4*l+:4]):16'b0;
 end
 assign folded[FOLD_WIDTH*l+:FOLD_WIDTH]=subtotal;assign targets[16*l+:16]=target;
end
for(d=0;d<16;d=d+1)begin:g_sum
 wire [FOLD_WIDTH-1:0] sel[0:9];
 for(l=0;l<10;l=l+1)begin:g_route
 assign sel[l]=targets[16*l+d]?folded[FOLD_WIDTH*l+:FOLD_WIDTH]:{FOLD_WIDTH{1'b0}};
 end
 wire signed [FOLD_WIDTH-1:0] lo=sel[0]|sel[1]|sel[2]|sel[3]|sel[4];
 wire signed [FOLD_WIDTH-1:0] hi=sel[5]|sel[6]|sel[7]|sel[8]|sel[9];
 reg signed [31:0] acc;
 always @(posedge clk)if(reset||clear)acc<=0;else if(sv)acc<=acc+lo+hi;
 assign result[32*d+:32]=acc;
end endgenerate
endmodule
