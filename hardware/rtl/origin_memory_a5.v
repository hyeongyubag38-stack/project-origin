module origin_memory_a5(
input wire clk,reset,start,wr_en,
input wire [9:0] wr_addr,input wire [7:0] wr_data,
input wire [1:0] mode,input wire [6:0] k_len,
output wire busy,output reg done,error,
output reg [31:0] cycles,read_bytes,
output reg [511:0] result);
reg [7:0] mem[0:1023];
reg [2:0] state;
localparam IDLE=0,CLEAR=1,FEED=2,SAVE=3;
reg [1:0] active_mode;
reg [6:0] k;
reg [7:0] t;
reg [63:0] shared_data;
reg [127:0] independent_data;
reg [7:0] sv;
reg [15:0] iv;
integer i,p,count;
wire [511:0] raw;
assign busy=state!=IDLE;
always @* begin
shared_data=0;independent_data=0;sv=0;iv=0;count=0;p=0;
if(state==FEED) begin
if(active_mode==0) begin
for(i=0;i<8;i=i+1) begin
p=$signed({1'b0,t})-(i/2)%2;
if(p>=0 && p<k) begin
independent_data[8*i+:8]=mem[64*i+p];
independent_data[64+8*i+:8]=mem[512+64*i+p];
iv[i]=1;iv[8+i]=1;count=count+2;
end end
end else begin
for(i=0;i<4;i=i+1) begin
p=$signed({1'b0,t})-(active_mode==1?i:i%2);
if(p>=0 && p<k) begin
shared_data[8*i+:8]=mem[64*i+p];
shared_data[32+8*i+:8]=mem[256+64*i+p];
sv[i]=1;sv[4+i]=1;count=count+2;
end end
end end
end
origin_reconfig_a4 array_unit(clk,reset || state==CLEAR,state==FEED,active_mode,shared_data,independent_data,sv,iv,raw);
always @(posedge clk) begin
if(reset) begin state<=IDLE;done<=0;error<=0;cycles<=0;read_bytes<=0;result<=0;active_mode<=0;k<=0;t<=0;end
else begin
done<=0;error<=0;
if(busy && (start || wr_en)) error<=1;
case(state)
IDLE: if(start) begin
if(wr_en || mode==3 || k_len==0 || k_len>64) error<=1;
else begin active_mode<=mode;k<=k_len;t<=0;cycles<=0;read_bytes<=0;state<=CLEAR;end
end else if(wr_en) mem[wr_addr]<=wr_data;
CLEAR: begin cycles<=cycles+1;state<=FEED;end
FEED: begin
cycles<=cycles+1;read_bytes<=read_bytes+count;
if(t==k+(active_mode==1?5:1)) state<=SAVE;
else t<=t+1;
end
SAVE: begin result<=raw;cycles<=cycles+1;done<=1;state<=IDLE;end
default: state<=IDLE;
endcase
end end
endmodule
