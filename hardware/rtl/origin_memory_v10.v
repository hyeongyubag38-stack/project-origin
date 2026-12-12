module origin_memory_v10(
input wire clk,reset,start,wr_en,wr_bank,
input wire [6:0] wr_addr,input wire signed [7:0] wr_data,
input wire [6:0] k_len,
output wire busy,output reg done,error,
output reg [31:0] cycles,
output wire signed [31:0] c00,c01,c10,c11);
reg signed [7:0] am[0:127],bm[0:127];
reg [1:0] state;
localparam IDLE=0,CLEAR=1,FEED=2;
reg [6:0] k;
reg [7:0] t;
assign busy=(state!=IDLE);
wire v0=(state==FEED && t<k);
wire v1=(state==FEED && t>0 && t<=k);
wire signed [7:0] a0=v0?am[t]:8'sd0;
wire signed [7:0] a1=v1?am[64+t-1]:8'sd0;
wire signed [7:0] b0=v0?bm[t]:8'sd0;
wire signed [7:0] b1=v1?bm[64+t-1]:8'sd0;
origin_systolic_v09 array_unit(clk,reset || state==CLEAR,state==FEED,a0,a1,b0,b1,v0,v1,v0,v1,c00,c01,c10,c11);
always @(posedge clk) begin
if(reset) begin state<=IDLE;done<=0;error<=0;cycles<=0;k<=0;t<=0;end
else begin
done<=0;error<=0;
case(state)
IDLE: begin
if(start) begin
if(k_len>64 || wr_en) error<=1;
else begin k<=k_len;t<=0;cycles<=0;state<=CLEAR;end
end else if(wr_en) begin
if(wr_bank) bm[wr_addr]<=wr_data;else am[wr_addr]<=wr_data;
end
end
CLEAR: begin
cycles<=cycles+1;
if(k==0) begin state<=IDLE;done<=1;end
else state<=FEED;
end
FEED: begin
cycles<=cycles+1;
if(t==k+1) begin state<=IDLE;done<=1;end
else t<=t+1;
end
default: state<=IDLE;
endcase
end
end
endmodule
