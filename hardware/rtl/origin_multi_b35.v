module origin_multi_b35 #(parameter GRANTS=2, parameter DEFER=0)(
input wire clk,reset,
input wire cmd_valid,input wire [1:0] cmd_tile,input wire [6:0] k_len,output wire cmd_ready,
input wire data_valid,input wire [63:0] data_in,output wire data_ready,
output wire [3:0] result_valid,input wire [3:0] result_ready,
output wire [511:0] result,
output reg [3:0] grant,
input wire release_jobs);
reg [7:0] mem[0:1023];
reg [2:0] state[0:3]; // empty, loading, clear, compute, result
reg [6:0] ks[0:3],t[0:3];
reg loading;
reg [1:0] lb,rr;
reg [4:0] offset;
reg [63:0] a,b;
reg [7:0] av,bv;
reg [3:0] clr;
wire cv,ct;
wire [511:0] raw;
assign cmd_ready=!loading && state[cmd_tile]==0 && k_len>0 && k_len<=64;
assign data_ready=loading;
integer s,g,n,i,p,ai,bi,count;
always @* begin
grant=0;clr=0;a=0;b=0;av=0;bv=0;count=0;g=0;p=0;ai=0;bi=0;
for(s=0;s<4;s=s+1) begin
g=(rr+s)%4;
if(state[g]==3 && count<GRANTS) begin grant[g]=1;count=count+1;end
end
for(n=0;n<4;n=n+1) begin
if(state[n]==2) clr[n]=1;
if(grant[n]) for(i=0;i<2;i=i+1) begin
p=$signed({1'b0,t[n]})-i;
ai=2*(2*(n/2)+i)+n%2;
bi=2*(2*(n%2)+i)+n/2;
if(p>=0 && p<ks[n]) begin
a[8*ai+:8]=mem[256*n+64*i+p];av[ai]=1;
b[8*bi+:8]=mem[256*n+128+64*i+p];bv[bi]=1;
end
end
end
end
origin_adaptive_b34 core(clk,reset,4'b0,clr,grant,a,b,av,bv,cv,ct,raw);
genvar z,l;
generate for(z=0;z<4;z=z+1) begin: tiles
assign result_valid[z]=state[z]==4;
for(l=0;l<4;l=l+1) begin: lanes
localparam P=8*(z/2)+2*(z%2)+4*(l/2)+l%2;
assign result[128*z+32*l+:32]=raw[32*P+:32];
end end endgenerate
integer j,w;
always @(posedge clk) begin
if(reset) begin
loading<=0;lb<=0;rr<=0;offset<=0;
for(j=0;j<4;j=j+1) begin state[j]<=0;ks[j]<=0;t[j]<=0;end
end else begin
if(cmd_valid && cmd_ready) begin
loading<=1;lb<=cmd_tile;offset<=0;state[cmd_tile]<=1;ks[cmd_tile]<=k_len;
end
if(data_valid && data_ready) begin
for(w=0;w<8;w=w+1) mem[256*lb+8*offset+w]<=data_in[8*w+:8];
if(offset==31) begin loading<=0;state[lb]<=DEFER?5:2;end
else offset<=offset+1;
end
for(j=0;j<4;j=j+1) begin
if(state[j]==5 && release_jobs) state[j]<=2;
if(state[j]==2) begin state[j]<=3;t[j]<=0;end
if(grant[j]) begin
if(t[j]==ks[j]+1) state[j]<=4;
else t[j]<=t[j]+1;
end
if(result_valid[j] && result_ready[j]) state[j]<=0;
end
if(grant!=0) rr<=rr+GRANTS;
end
end
endmodule
