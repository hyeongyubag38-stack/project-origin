module origin_memory_v1(
input wire clk,reset,
input wire cmd_valid,auto_mode,
input wire [3:0] requested_mask,
input wire [6:0] k_len,
input wire [4:0] bandwidth,
output wire cmd_ready,
input wire data_valid,
input wire [63:0] data_in,
output wire data_ready,
output reg result_valid,
input wire result_ready,
output reg [511:0] result,
output reg [3:0] result_mask,
output reg [31:0] result_reads,result_cycles,
output wire computing);
reg [7:0] mem[0:1023];
reg [1:0] status[0:1]; // empty, loading, ready, computing
reg mode[0:1];reg [3:0] masks[0:1];reg [6:0] ks[0:1];reg [4:0] bws[0:1];
reg head,tail,loading;
reg [5:0] word_index;
reg [2:0] state;
reg [6:0] t;
reg [15:0] staged;
reg [63:0] stage_a,stage_b;
reg [31:0] reads,cycles;
wire [3:0] links;
wire ready,changed,invalid,cv,ct;
wire [511:0] raw;
wire launch=state==0 && status[head]==2 && !result_valid;
assign computing=state!=0;
assign cmd_ready=!reset&&!loading&&status[tail]==0&&k_len>=1&&k_len<=64&&(bandwidth==4||bandwidth==8||bandwidth==16)&&(auto_mode||requested_mask==0||requested_mask==1||requested_mask==2||requested_mask==3||requested_mask==4||requested_mask==8||requested_mask==12||requested_mask==15);
assign data_ready=loading&&!reset;
origin_topology_v1 selector(clk,reset,launch,mode[head],masks[head],ks[head],bws[head],{4{computing}},ready,links,changed,invalid);
reg [15:0] need,take;
reg [63:0] next_a,next_b;
integer addr[0:15];
integer i,j,p,rs,cs,l,n,last_step;
wire advance=state==2 && ((staged|take)==need);
origin_adaptive_b34 core(clk,reset,links,state==1?4'hf:4'h0,advance?4'hf:4'h0,next_a,next_b,need[7:0],need[15:8],cv,ct,raw);
always_comb begin
need=0;take=0;next_a=stage_a;next_b=stage_b;
p=0;rs=0;cs=0;n=0;l=0;
last_step=ks[head]+1;
if(links!=0) last_step=ks[head]+3;
if(links==15) last_step=ks[head]+5;
for(i=0;i<16;i=i+1) addr[i]=0;
if(state==2) begin
for(i=0;i<4;i=i+1) for(j=0;j<2;j=j+1) begin
if(j==0||!links[i/2]) begin
rs=(i>=2&&!links[2+j])?2:0;
p=$signed({1'b0,t})-(i-rs);
if(p>=0&&p<ks[head]) begin need[2*i+j]=1;addr[2*i+j]=512*head+64*i+p;end
end
if(j==0||!links[2+i/2]) begin
cs=(i>=2&&!links[j])?2:0;
p=$signed({1'b0,t})-(i-cs);
if(p>=0&&p<ks[head]) begin need[8+2*i+j]=1;addr[8+2*i+j]=512*head+256+64*i+p;end
end
end
for(l=0;l<16;l=l+1) if(need[l]&&!staged[l]&&n<bws[head]) begin
take[l]=1;n=n+1;
if(l<8) next_a[8*l+:8]=mem[addr[l]];
else next_b[8*(l-8)+:8]=mem[addr[l]];
end
end
end
integer w;
always @(posedge clk) begin
if(reset) begin
status[0]<=0;status[1]<=0;head<=0;tail<=0;loading<=0;word_index<=0;state<=0;t<=0;staged<=0;stage_a<=0;stage_b<=0;reads<=0;cycles<=0;result_valid<=0;result<=0;result_mask<=0;result_reads<=0;result_cycles<=0;
end else begin
if(result_valid&&result_ready) result_valid<=0;
if(cmd_valid&&cmd_ready) begin status[tail]<=1;mode[tail]<=auto_mode;masks[tail]<=requested_mask;ks[tail]<=k_len;bws[tail]<=bandwidth;loading<=1;word_index<=0;end
if(data_valid&&data_ready) begin
for(w=0;w<8;w=w+1) mem[512*tail+8*word_index+w]<=data_in[8*w+:8];
if(word_index==63) begin status[tail]<=2;tail<=!tail;loading<=0;end else word_index<=word_index+1;
end
case(state)
0: if(launch) begin status[head]<=3;state<=1;reads<=0;cycles<=0;end
1: begin state<=2;t<=0;staged<=0;stage_a<=0;stage_b<=0;end
2: begin
reads<=reads+n;cycles<=cycles+1;
if(advance) begin staged<=0;stage_a<=0;stage_b<=0;if(t==last_step) state<=3;else t<=t+1;end
else begin staged<=staged|take;stage_a<=next_a;stage_b<=next_b;end
end
3: begin result<=raw;result_mask<=links;result_reads<=reads;result_cycles<=cycles;result_valid<=1;status[head]<=0;head<=!head;state<=0;end
default: state<=0;
endcase
end
end
endmodule
