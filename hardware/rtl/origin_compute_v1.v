module origin_compute_v1(
input wire clk,reset,start,auto_mode,
input wire [3:0] requested_mask,
input wire [6:0] k_len,
input wire [4:0] bandwidth,
input wire [2047:0] a_matrix,b_matrix,
output wire busy,
output reg done,error,
output wire [3:0] links,
output reg [511:0] result);
reg [2:0] state;
reg [6:0] k,t;
reg [2047:0] aa,bb;
wire ready,changed,invalid,cv,ct;
wire [511:0] raw;
reg [63:0] a,b;
reg [7:0] av,bv;
reg [3:0] en,clr;
assign busy=state!=0;
origin_topology_v1 selector(clk,reset,start&&state==0,auto_mode,requested_mask,k_len,bandwidth,{4{busy}},ready,links,changed,invalid);
origin_adaptive_b34 core(clk,reset,links,clr,en,a,b,av,bv,cv,ct,raw);
integer i,j,p,ai,bi,rs,cs;
always @* begin
a=0;b=0;av=0;bv=0;en=0;clr=0;
p=0;ai=0;bi=0;rs=0;cs=0;
if(state==2) clr=15;
if(state==3) begin
en=15;
for(i=0;i<4;i=i+1) for(j=0;j<2;j=j+1) begin
// A enters at each disconnected horizontal boundary.
if(j==0 || !links[i/2]) begin
rs=(i>=2 && !links[2+j])?2:0;
p=$signed({1'b0,t})-(i-rs);
ai=2*i+j;
if(p>=0 && p<k) begin a[8*ai+:8]=aa[8*(64*i+p)+:8];av[ai]=1;end
end
// B enters at each disconnected vertical boundary.
if(j==0 || !links[2+i/2]) begin
cs=(i>=2 && !links[j])?2:0;
p=$signed({1'b0,t})-(i-cs);
bi=2*i+j;
if(p>=0 && p<k) begin b[8*bi+:8]=bb[8*(64*i+p)+:8];bv[bi]=1;end
end
end
end
end
always @(posedge clk) begin
if(reset) begin state<=0;k<=0;t<=0;aa<=0;bb<=0;result<=0;done<=0;error<=0;end
else begin
done<=0;error<=0;
case(state)
0: if(start) begin k<=k_len;aa<=a_matrix;bb<=b_matrix;state<=1;end
1: if(invalid||k==0||k>64) begin error<=1;state<=0;end else state<=2;
2: begin t<=0;state<=3;end
3: if(t==k+5) state<=4;else t<=t+1;
4: begin result<=raw;done<=1;state<=0;end
default: state<=0;
endcase
end
end
endmodule
