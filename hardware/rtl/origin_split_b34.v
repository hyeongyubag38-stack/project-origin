module origin_split_b34(
input wire clk,reset,start,split,
input wire [6:0] k_len,
input wire [2047:0] operands,
output wire busy,
output wire result_valid,
input wire result_ready,
output wire [127:0] result);
reg [2:0] state;
reg [6:0] k,cut,t,u;
reg divided;
reg [2047:0] mem;
reg [63:0] a,b;
reg [7:0] av,bv;
reg [3:0] en,clr;
wire [511:0] raw;
wire cv,ct,rr,rv;
wire [127:0] reduced;
reg [127:0] single_result;
reg single_valid;
assign busy=state!=0 || result_valid;
assign result_valid=single_valid || rv;
assign result=single_valid?single_result:reduced;
integer i,p;
always @* begin
a=0;b=0;av=0;bv=0;en=0;clr=0;p=0;
if(state==1) clr=3;
if(state==2) begin
en[0]=1;
for(i=0;i<2;i=i+1) begin
p=$signed({1'b0,t})-i;
if(p>=0 && p<cut) begin
a[16*i+:8]=mem[8*(64*i+p)+:8];av[2*i]=1;
b[16*i+:8]=mem[8*(128+64*i+p)+:8];bv[2*i]=1;
end
end
if(divided) begin
en[1]=1;
for(i=0;i<2;i=i+1) begin
p=$signed({1'b0,u})-i;
if(p>=0 && p<k-cut) begin
a[16*i+8+:8]=mem[8*(64*i+cut+p)+:8];av[2*i+1]=1;
b[16*(i+2)+:8]=mem[8*(128+64*i+cut+p)+:8];bv[2*(i+2)]=1;
end
end
end
end
end
origin_adaptive_b34 core(clk,reset,4'b0,clr,en,a,b,av,bv,cv,ct,raw);
origin_reduce_b34 reducer(clk,reset,state==3 && divided,rr,2'd0,2'd1,raw,rv,result_ready,reduced);
always @(posedge clk) begin
if(reset) begin state<=0;k<=0;cut<=0;t<=0;u<=0;divided<=0;mem<=0;single_valid<=0;single_result<=0;end
else begin
if(single_valid && result_ready) single_valid<=0;
case(state)
0: if(start && !result_valid && k_len>0 && k_len<=64) begin
k<=k_len;cut<=k_len;t<=0;u<=0;divided<=0;mem<=operands;state<=1;
end
1: state<=2;
2: begin
if(split && !divided && t+2<k) begin
cut<=t+1+(k-t-1)/2;divided<=1;u<=0;
end else if(divided && u<k-cut+2) u<=u+1;
if(t<cut+2) t<=t+1;
if(t>=cut+1 && (!divided || u>=k-cut+1)) state<=3;
end
3: if(divided) begin if(rr) state<=0;end
else begin single_result<={raw[159:128],raw[191:160],raw[63:32],raw[31:0]};state<=0;single_valid<=1;end
endcase
end
end
endmodule
