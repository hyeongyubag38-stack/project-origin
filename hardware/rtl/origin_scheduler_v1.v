module origin_scheduler_v1(
input wire clk,reset,
input wire cmd_valid,input wire [6:0] k_len,output wire cmd_ready,
input wire [4:0] bandwidth,output reg [1:0] cmd_tile,
output wire idle,
input wire data_valid,input wire [63:0] data_in,output wire data_ready,
output wire [3:0] result_valid,input wire [3:0] result_ready,
output wire [511:0] result,
output reg [3:0] grant,
input wire auto_enable,output reg split_valid,output reg [1:0] owner,helper,output wire split_ready);
reg [7:0] mem[0:1023];
reg free_found;
integer f;
wire [2:0] grant_limit=bandwidth==16?3'd4:bandwidth==8?3'd2:3'd1;
wire bw_valid=bandwidth==4||bandwidth==8||bandwidth==16;
assign idle=!loading && state[0]==0 && state[1]==0 && state[2]==0 && state[3]==0;
always_comb begin
cmd_tile=0;free_found=0;
for(f=0;f<4;f=f+1) if(!free_found&&state[f]==0) begin cmd_tile=f;free_found=1;end
end
reg [2:0] state[0:3]; // empty, loading, clear, compute, result
reg [6:0] ks[0:3],t[0:3];
reg [1:0] source[0:3],partner[0:3];
reg paired[0:3],is_helper[0:3];
reg [6:0] base[0:3];
wire adjacent=(owner^helper)==1 || (owner^helper)==2;
assign split_ready=adjacent && state[owner]==3 && !paired[owner] && !is_helper[owner] && state[helper]==0 && t[owner]+2<ks[owner] && !(cmd_valid && cmd_ready && cmd_tile==helper);
wire split_fire=split_valid && split_ready;
wire [6:0] cut=t[owner]+1+(ks[owner]-t[owner]-1)/2;
integer ao,ah,active_count,remaining,boundary,old_time,new_time,left_time,right_time,best_gain;
always @* begin
split_valid=0;owner=0;helper=0;active_count=0;remaining=0;boundary=0;old_time=0;new_time=0;left_time=0;right_time=0;best_gain=0;
for(ao=0;ao<4;ao=ao+1) if(state[ao]==2 || state[ao]==3) active_count=active_count+1;
if(auto_enable && bw_valid && !cmd_valid && !loading && active_count<grant_limit) begin
for(ao=0;ao<4;ao=ao+1) begin
if(state[ao]==3 && !paired[ao] && !is_helper[ao] && t[ao]+2<ks[ao]) begin
remaining=ks[ao]-t[ao];
boundary=t[ao]+1+(remaining-1)/2;
old_time=remaining+2;
left_time=boundary-t[ao]+2;
right_time=ks[ao]-boundary+4;
new_time=(left_time>right_time?left_time:right_time)+2;
for(ah=0;ah<4;ah=ah+1) begin
if(state[ah]==0 && ((ao^ah)==1 || (ao^ah)==2) && old_time-new_time>best_gain) begin
best_gain=old_time-new_time;owner=ao;helper=ah;split_valid=1;
end
end
end
end
end
end
reg loading;
reg [1:0] lb,rr;
reg [4:0] offset;
reg [63:0] a,b;
reg [7:0] av,bv;
reg [3:0] clr;
wire cv,ct;
wire [511:0] raw;
assign cmd_ready=!reset && bw_valid && !loading && free_found && k_len>0 && k_len<=64;
assign data_ready=loading&&!reset;
integer s,g,n,i,p,ai,bi,count;
always @* begin
grant=0;clr=0;a=0;b=0;av=0;bv=0;count=0;g=0;p=0;ai=0;bi=0;
for(s=0;s<4;s=s+1) begin
g=(rr+s)%4;
if(bw_valid && state[g]==3 && count<grant_limit) begin grant[g]=1;count=count+1;end
end
for(n=0;n<4;n=n+1) begin
if(state[n]==2) clr[n]=1;
if(grant[n]) for(i=0;i<2;i=i+1) begin
p=$signed({1'b0,t[n]})-i;
ai=2*(2*(n/2)+i)+n%2;
bi=2*(2*(n%2)+i)+n/2;
if(p>=0 && p<ks[n]) begin
a[8*ai+:8]=mem[256*source[n]+64*i+base[n]+p];av[ai]=1;
b[8*bi+:8]=mem[256*source[n]+128+64*i+base[n]+p];bv[bi]=1;
end
end
end
end
origin_adaptive_b34 core(clk,reset,4'b0,clr,grant,a,b,av,bv,cv,ct,raw);
genvar z,l;
generate for(z=0;z<4;z=z+1) begin: tiles
assign result_valid[z]=state[z]==4 && !is_helper[z] && (!paired[z] || state[partner[z]]==4);
for(l=0;l<4;l=l+1) begin: lanes
localparam P=8*(z/2)+2*(z%2)+4*(l/2)+l%2;
wire [1:0] h=partner[z];
wire [4:0] hp=8*(h/2)+2*(h%2)+4*(l/2)+l%2;
assign result[128*z+32*l+:32]=raw[32*P+:32]+(paired[z]?raw[32*hp+:32]:32'd0);
end end endgenerate
integer j,w;
always @(posedge clk) begin
if(reset) begin
loading<=0;lb<=0;rr<=0;offset<=0;
for(j=0;j<4;j=j+1) begin state[j]<=0;ks[j]<=0;t[j]<=0;source[j]<=j;partner[j]<=0;paired[j]<=0;is_helper[j]<=0;base[j]<=0;end
end else begin
if(cmd_valid && cmd_ready) begin
loading<=1;lb<=cmd_tile;offset<=0;state[cmd_tile]<=1;ks[cmd_tile]<=k_len;source[cmd_tile]<=cmd_tile;base[cmd_tile]<=0;paired[cmd_tile]<=0;is_helper[cmd_tile]<=0;
end
if(data_valid && data_ready) begin
for(w=0;w<8;w=w+1) mem[256*lb+8*offset+w]<=data_in[8*w+:8];
if(offset==31) begin loading<=0;state[lb]<=2;end
else offset<=offset+1;
end
for(j=0;j<4;j=j+1) begin
if(state[j]==2) begin state[j]<=3;t[j]<=0;end
if(grant[j]) begin
if(t[j]==ks[j]+1) state[j]<=4;
else t[j]<=t[j]+1;
end
if(result_valid[j] && result_ready[j]) begin
state[j]<=0;
if(paired[j]) begin state[partner[j]]<=0;is_helper[partner[j]]<=0;end
paired[j]<=0;
end
end
if(split_fire) begin
ks[owner]<=cut;paired[owner]<=1;partner[owner]<=helper;
state[helper]<=2;source[helper]<=source[owner];base[helper]<=cut;ks[helper]<=ks[owner]-cut;is_helper[helper]<=1;paired[helper]<=0;
end
if(grant!=0) rr<=rr+grant_limit;
end
end
endmodule
