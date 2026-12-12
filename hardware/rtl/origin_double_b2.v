module origin_double_b2(
input wire clk,reset,
input wire cmd_valid,input wire [1:0] mode,input wire [6:0] k_len,
output wire cmd_ready,
input wire data_valid,input wire [63:0] data_in,output wire data_ready,
output reg result_valid,input wire result_ready,output reg [511:0] result);
reg [7:0] mem[0:1023];
reg [1:0] status[0:1]; // 0 empty, 1 loading, 2 ready, 3 computing
reg [1:0] modes[0:1];reg [6:0] ks[0:1];
reg merged,loading,lb,head,tail;
reg [10:0] size_bytes,offset;
reg [2:0] state;reg [7:0] t;
wire [10:0] need=mode==0?({4'b0,k_len}<<4):({4'b0,k_len}<<3);
assign cmd_ready=!loading && !merged && mode!=3 && k_len>0 && k_len<=64 &&
 (need>512?(status[0]==0 && status[1]==0 && head==tail):status[tail]==0);
assign data_ready=loading;
reg [63:0] sd;reg [127:0] id;reg [7:0] sv;reg [15:0] iv;
integer i,p,base,j;
wire [511:0] raw;
always @* begin
sd=0;id=0;sv=0;iv=0;p=0;base=merged?0:512*head;
if(state==2) begin
if(modes[head]==0) begin
for(i=0;i<8;i=i+1) begin
p=$signed({1'b0,t})-(i/2)%2;
if(p>=0 && p<ks[head]) begin
id[8*i+:8]=mem[base+i*ks[head]+p];
id[64+8*i+:8]=mem[base+(8+i)*ks[head]+p];iv[i]=1;iv[8+i]=1;
end end
end else begin
for(i=0;i<4;i=i+1) begin
p=$signed({1'b0,t})-(modes[head]==1?i:i%2);
if(p>=0 && p<ks[head]) begin
sd[8*i+:8]=mem[base+i*ks[head]+p];
sd[32+8*i+:8]=mem[base+(4+i)*ks[head]+p];sv[i]=1;sv[4+i]=1;
end end
end end end
origin_reconfig_a4 array_unit(clk,reset || state==1,state==2,modes[head],sd,id,sv,iv,raw);
always @(posedge clk) begin
if(reset) begin
status[0]<=0;status[1]<=0;merged<=0;loading<=0;lb<=0;head<=0;tail<=0;
size_bytes<=0;offset<=0;state<=0;t<=0;result_valid<=0;result<=0;
end else begin
if(result_valid && result_ready) result_valid<=0;
if(cmd_valid && cmd_ready) begin
loading<=1;lb<=tail;offset<=0;size_bytes<=need;
modes[tail]<=mode;ks[tail]<=k_len;status[tail]<=1;
if(need>512) begin merged<=1;status[!tail]<=1;end
tail<=!tail;
end
if(data_valid && data_ready) begin
for(j=0;j<8;j=j+1) mem[(merged?0:512*lb)+offset+j]<=data_in[8*j+:8];
if(offset+8==size_bytes) begin loading<=0;status[lb]<=2;end
else offset<=offset+8;
end
case(state)
0: if(status[head]==2) begin status[head]<=3;state<=1;t<=0;end
1: state<=2;
2: if(t==ks[head]+(modes[head]==1?5:1)) state<=3;else t<=t+1;
3: if(!result_valid || result_ready) begin
result<=raw;result_valid<=1;status[head]<=0;
if(merged) begin status[!head]<=0;merged<=0;end
head<=!head;state<=0;
end
endcase
end end
endmodule
