// PACKED_INPUT=0 preserves the legacy fixed 64-byte lane transfer.
// PACKED_INPUT=1 sends ceil(K/8) 64-bit beats per lane, A lanes then B lanes.
// Physical memory lane pitch remains 64 bytes; bytes beyond K are never read.
// PREFETCH_INPUT=1: mode handshake selects the ingress mode; adaptive_mode
// still identifies the active compute/result mode. A single pending transition
// can stage operands in unoccupied regions of the SAME 1KiB memory.
// Host contract: latch ingress mode at mode_valid && mode_ready. Keep clk
// running; idle reports data-path quiescence, not pending-mode commitment.
// After request acceptance, wait for adaptive_mode == requested mode and
// mode_ready before treating mode transition as settled. See docs/REV08_VALIDATION.md.
module origin_top_v1 #(parameter PACKED_INPUT=0, parameter PREFETCH_INPUT=0)(
input wire clk,reset,
input wire mode_request,mode_valid,output wire mode_ready,output reg adaptive_mode,
input wire cmd_valid,auto_enable,input wire [3:0] requested_mask,input wire [6:0] k_len,input wire [4:0] bandwidth,
output wire cmd_ready,output wire [1:0] cmd_tile,
input wire data_valid,input wire [63:0] data_in,output wire data_ready,
output wire [3:0] result_valid,input wire [3:0] result_ready,output wire [511:0] result,
output wire idle,output wire split_fire);
reg [7:0] mem[0:1023];
reg [4:0] adaptive_bw;
reg ingress_mode;
wire input_mode=PREFETCH_INPUT ? ingress_mode : adaptive_mode;
wire mode_pending=input_mode!=adaptive_mode;
wire matrix_loading,adaptive_loading;
wire [3:0] matrix_live,adaptive_live;
// Each bit is a 256-byte physical region. Matrix slots occupy two regions.
wire [1:0] matrix_allow=PREFETCH_INPUT ? {!(|adaptive_live[3:2]),!(|adaptive_live[1:0])} : 2'b11;
wire [3:0] adaptive_allow=PREFETCH_INPUT ? ~matrix_live : 4'b1111;
wire matrix_run=!PREFETCH_INPUT || !adaptive_mode;
wire adaptive_run=!PREFETCH_INPUT || adaptive_mode;
wire mi,si,mc,sc,md,sd,mv;
wire [3:0] sv,ml,mclr,men,sclr,sen,grant;
wire [63:0] ma,mb,sa,sb;
wire [7:0] mav,mbv,sav,sbv;
wire [511:0] mr,sr,raw;
wire [159:0] maddr,saddr,addr;
assign addr=adaptive_mode?saddr:maddr;
wire [127:0] rd;
wire mw,sw;wire [9:0] mwa,swa;
wire [3:0] result_mask;wire [31:0] reads,cycles;
wire computing,split_valid,split_ready,cv,ct;
wire [1:0] owner,helper;
assign idle=mi&&si;
wire active_idle=adaptive_mode?si:mi;
assign mode_ready=!reset&&(PREFETCH_INPUT ? (!mode_pending && !(input_mode?adaptive_loading:matrix_loading)) : idle);
wire allow_cmd=!reset&&!mode_valid;
wire bw_ok=bandwidth==4||bandwidth==8||bandwidth==16;
wire bw_match=bw_ok&&(si||bandwidth==adaptive_bw);
assign cmd_ready=allow_cmd&&(input_mode?(sc&&bw_match):mc);
assign data_ready=input_mode?sd:md;
assign result_valid=adaptive_mode?sv:{3'b0,mv};
assign result=adaptive_mode?sr:mr;
assign split_fire=adaptive_mode&&split_valid&&split_ready;
always @(posedge clk) begin
if(reset) begin adaptive_mode<=0;ingress_mode<=0;adaptive_bw<=8;end
else begin
if(mode_valid&&mode_ready) begin
 ingress_mode<=mode_request;
 if(!PREFETCH_INPUT || active_idle) adaptive_mode<=mode_request;
end else if(PREFETCH_INPUT && mode_pending && active_idle) adaptive_mode<=input_mode;
if(input_mode&&cmd_valid&&cmd_ready&&si) adaptive_bw<=bandwidth;
end
end
wire [4:0] sbw=si?bandwidth:adaptive_bw;
origin_matrix_ctrl_v1 #(.PACKED_INPUT(PACKED_INPUT)) matrix(clk,reset,cmd_valid&&allow_cmd&&!input_mode,auto_enable,requested_mask,k_len,bandwidth,mc,data_valid&&!input_mode,data_in,md,mv,result_ready[0]&&!adaptive_mode,mr,result_mask,reads,cycles,computing,mi,ml,mclr,men,ma,mb,mav,mbv,raw,maddr,rd,mw,mwa,matrix_run,matrix_allow,matrix_live,matrix_loading);
origin_adaptive_ctrl_v1 #(.PACKED_INPUT(PACKED_INPUT)) scheduler(clk,reset,cmd_valid&&allow_cmd&&input_mode&&bw_match,k_len,sc,sbw,cmd_tile,si,data_valid&&input_mode,data_in,sd,sv,result_ready&{4{adaptive_mode}},sr,grant,auto_enable&&input_mode,split_valid,owner,helper,split_ready,sclr,sen,sa,sb,sav,sbv,raw,saddr,rd,sw,swa,adaptive_run,adaptive_allow,adaptive_live,adaptive_loading);
origin_adaptive_b34 core(clk,reset,adaptive_mode?4'b0:ml,adaptive_mode?sclr:mclr,adaptive_mode?sen:men,adaptive_mode?sa:ma,adaptive_mode?sb:mb,adaptive_mode?sav:mav,adaptive_mode?sbv:mbv,cv,ct,raw);
genvar g;generate for(g=0;g<16;g=g+1) begin: read_ports
assign rd[8*g+:8]=mem[addr[10*g+:10]];
end endgenerate
integer w;always @(posedge clk) if(!reset&&(input_mode?sw:mw))
for(w=0;w<8;w=w+1) mem[(input_mode?swa:mwa)+w]<=data_in[8*w+:8];
endmodule

module origin_matrix_ctrl_v1 #(parameter PACKED_INPUT=0)(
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
output wire computing,idle,
output wire [3:0] core_links,core_clear,core_enable,
output wire [63:0] core_a,core_b,
output wire [7:0] core_av,core_bv,
input wire [511:0] raw,
output wire [159:0] rd_addr,input wire [127:0] rd_data,
output wire wr_en,output wire [9:0] wr_addr,
input wire run_enable,input wire [1:0] load_allow,
output wire [3:0] live_mask,output wire load_busy);
assign idle=!loading && status[0]==0 && status[1]==0 && state==0 && !result_valid;
assign wr_en=data_valid&&data_ready;
assign wr_addr=512*tail+8*word_index;
reg [1:0] status[0:1]; // empty, loading, ready, computing
assign live_mask={{2{status[1]!=0}},{2{status[0]!=0}}};
assign load_busy=loading;
reg mode[0:1];reg [3:0] masks[0:1];reg [6:0] ks[0:1];reg [4:0] bws[0:1];
reg head,tail,loading;
// When completely empty, either matrix slot can become the head/tail.
// In-flight FIFO ordering is unchanged; no remap while any job/result lives.
wire alloc_slot=(idle && !load_allow[tail] && load_allow[!tail]) ? !tail : tail;
reg [5:0] word_index;
// Track the physical beat address: [5:3] lane, [2:0] beat in lane.
// ks[tail] is captured on command acceptance and stable during loading.
wire [3:0] load_beats=({1'b0,ks[tail]}+8'd7)>>3;
wire lane_end=({1'b0,word_index[2:0]}+4'd1)==load_beats;
reg [2:0] state;
reg [6:0] t;
reg [15:0] staged;
reg [63:0] stage_a,stage_b;
reg [31:0] reads,cycles;
wire [3:0] links;
wire ready,changed,invalid,cv,ct;

wire launch=run_enable && state==0 && status[head]==2 && !result_valid;
assign computing=state!=0;
assign cmd_ready=!reset&&!loading&&load_allow[alloc_slot]&&status[alloc_slot]==0&&k_len>=1&&k_len<=64&&(bandwidth==4||bandwidth==8||bandwidth==16)&&(auto_mode||requested_mask==0||requested_mask==1||requested_mask==2||requested_mask==3||requested_mask==4||requested_mask==8||requested_mask==12||requested_mask==15);
assign data_ready=loading&&!reset;
origin_topology_v1 selector(clk,reset,launch,mode[head],masks[head],ks[head],bws[head],{4{computing}},ready,links,changed,invalid);
reg [15:0] need,take;
reg [63:0] next_a,next_b;
integer addr[0:15];
integer i,j,p,rs,cs,l,n,last_step;
wire advance=state==2 && ((staged|take)==need);
assign core_links=links;assign core_clear=state==1?15:0;assign core_enable=advance?15:0;
assign core_a=next_a;assign core_b=next_b;assign core_av=need[7:0];assign core_bv=need[15:8];
genvar ra;generate for(ra=0;ra<16;ra=ra+1) begin: addresses
assign rd_addr[10*ra+:10]=addr[ra];
end endgenerate
always_comb begin
need=0;take=0;next_a=stage_a;next_b=stage_b;
p=0;rs=0;cs=0;n=0;l=0;j=0;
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
if(l<8) next_a[8*l+:8]=rd_data[8*l+:8];
else next_b[8*(l-8)+:8]=rd_data[8*l+:8];
end
end
end
integer w;
always @(posedge clk) begin
if(reset) begin
status[0]<=0;status[1]<=0;head<=0;tail<=0;loading<=0;word_index<=0;state<=0;t<=0;staged<=0;stage_a<=0;stage_b<=0;reads<=0;cycles<=0;result_valid<=0;result<=0;result_mask<=0;result_reads<=0;result_cycles<=0;
end else begin
if(result_valid&&result_ready) result_valid<=0;
if(cmd_valid&&cmd_ready) begin
 status[alloc_slot]<=1;mode[alloc_slot]<=auto_mode;masks[alloc_slot]<=requested_mask;ks[alloc_slot]<=k_len;bws[alloc_slot]<=bandwidth;loading<=1;word_index<=0;
 if(alloc_slot!=tail) begin head<=alloc_slot;tail<=alloc_slot;end
end
if(data_valid&&data_ready) begin

if(PACKED_INPUT ? (lane_end && word_index[5:3]==3'd7) : (word_index==63)) begin
 status[tail]<=2;tail<=!tail;loading<=0;
end else if(PACKED_INPUT && lane_end) begin
 word_index<={word_index[5:3]+3'd1,3'b000};
end else word_index<=word_index+1;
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

module origin_adaptive_ctrl_v1 #(parameter PACKED_INPUT=0)(
input wire clk,reset,
input wire cmd_valid,input wire [6:0] k_len,output wire cmd_ready,
input wire [4:0] bandwidth,output reg [1:0] cmd_tile,
output wire idle,
input wire data_valid,input wire [63:0] data_in,output wire data_ready,
output wire [3:0] result_valid,input wire [3:0] result_ready,
output wire [511:0] result,
output reg [3:0] grant,
input wire auto_enable,output reg split_valid,output reg [1:0] owner,helper,output wire split_ready,
output wire [3:0] core_clear,core_enable,
output wire [63:0] core_a,core_b,
output wire [7:0] core_av,core_bv,
input wire [511:0] raw,
output reg [159:0] rd_addr,input wire [127:0] rd_data,
output wire wr_en,output wire [9:0] wr_addr,
input wire run_enable,input wire [3:0] load_allow,
output wire [3:0] live_mask,output wire load_busy);
assign wr_en=data_valid&&data_ready;
assign wr_addr=256*lb+8*offset;
reg free_found;
integer f;
wire [2:0] grant_limit=bandwidth==16?3'd4:bandwidth==8?3'd2:3'd1;
wire bw_valid=bandwidth==4||bandwidth==8||bandwidth==16;
assign idle=!loading && state[0]==0 && state[1]==0 && state[2]==0 && state[3]==0;
always_comb begin
cmd_tile=0;free_found=0;
for(f=0;f<4;f=f+1) if(!free_found&&state[f]==0&&load_allow[f]) begin cmd_tile=f;free_found=1;end
end
reg [2:0] state[0:3]; // empty, loading, clear, compute, result
reg [6:0] ks[0:3],t[0:3];
reg [1:0] source[0:3],partner[0:3];
reg paired[0:3],is_helper[0:3];
// REV03: automatic split permission belongs to each accepted owner job.
reg [3:0] auto_job;
reg [6:0] base[0:3];
wire adjacent=(owner^helper)==1 || (owner^helper)==2;
assign split_ready=!reset && run_enable && auto_job[owner] && adjacent && state[owner]==3 && !paired[owner] && !is_helper[owner] && state[helper]==0 && t[owner]+2<ks[owner] && !(cmd_valid && cmd_ready && cmd_tile==helper);
wire split_fire=split_valid && split_ready;
wire [6:0] cut=t[owner]+1+(ks[owner]-t[owner]-1)/2;
integer ao,ah,active_count,remaining,boundary,old_time,new_time,left_time,right_time,best_gain;
always @* begin
split_valid=0;owner=0;helper=0;active_count=0;remaining=0;boundary=0;old_time=0;new_time=0;left_time=0;right_time=0;best_gain=0;ah=0;
for(ao=0;ao<4;ao=ao+1) if(state[ao]==2 || state[ao]==3) active_count=active_count+1;
if(!reset && run_enable && bw_valid && !cmd_valid && !loading && active_count<grant_limit) begin
for(ao=0;ao<4;ao=ao+1) begin
if(auto_job[ao] && state[ao]==3 && !paired[ao] && !is_helper[ao] && t[ao]+2<ks[ao]) begin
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
assign load_busy=loading;
// Helpers read their owner's memory, never write/use their own slot.
// The owner stays live until its final joined result is accepted.
genvar live_i;
generate for(live_i=0;live_i<4;live_i=live_i+1) begin: live_regions
 assign live_mask[live_i]=state[live_i]!=0 && !is_helper[live_i];
end endgenerate
reg [1:0] lb,rr;
reg [4:0] offset;
// [4:3] lane, [2:0] beat in lane; loading owner K is latched in ks[lb].
wire [3:0] load_beats=({1'b0,ks[lb]}+8'd7)>>3;
wire lane_end=({1'b0,offset[2:0]}+4'd1)==load_beats;
reg [63:0] a,b;
reg [7:0] av,bv;
reg [3:0] clr;
wire cv,ct;

assign cmd_ready=!reset && bw_valid && !loading && free_found && k_len>0 && k_len<=64;
assign data_ready=loading&&!reset;
integer s,g,n,i,p,ai,bi,count;
always @* begin
rd_addr=0;grant=0;clr=0;a=0;b=0;av=0;bv=0;count=0;g=0;p=0;ai=0;bi=0;i=0;
for(s=0;s<4;s=s+1) begin
g=(rr+s)%4;
if(run_enable && bw_valid && state[g]==3 && count<grant_limit) begin grant[g]=1;count=count+1;end
end
for(n=0;n<4;n=n+1) begin
if(run_enable && state[n]==2) clr[n]=1;
if(grant[n]) for(i=0;i<2;i=i+1) begin
p=$signed({1'b0,t[n]})-i;
ai=2*(2*(n/2)+i)+n%2;
bi=2*(2*(n%2)+i)+n/2;
if(p>=0 && p<ks[n]) begin
rd_addr[10*ai+:10]=256*source[n]+64*i+base[n]+p;a[8*ai+:8]=rd_data[8*ai+:8];av[ai]=1;
rd_addr[10*(8+bi)+:10]=256*source[n]+128+64*i+base[n]+p;b[8*bi+:8]=rd_data[8*(8+bi)+:8];bv[bi]=1;
end
end
end
end
assign core_clear=clr;assign core_enable=grant;assign core_a=a;assign core_b=b;assign core_av=av;assign core_bv=bv;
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
loading<=0;lb<=0;rr<=0;offset<=0;auto_job<=0;
for(j=0;j<4;j=j+1) begin state[j]<=0;ks[j]<=0;t[j]<=0;source[j]<=j;partner[j]<=0;paired[j]<=0;is_helper[j]<=0;base[j]<=0;end
end else begin
if(cmd_valid && cmd_ready) begin
loading<=1;lb<=cmd_tile;offset<=0;state[cmd_tile]<=1;auto_job[cmd_tile]<=auto_enable;ks[cmd_tile]<=k_len;source[cmd_tile]<=cmd_tile;base[cmd_tile]<=0;paired[cmd_tile]<=0;is_helper[cmd_tile]<=0;
end
if(data_valid && data_ready) begin

if(PACKED_INPUT ? (lane_end && offset[4:3]==2'd3) : (offset==31)) begin
 loading<=0;state[lb]<=2;
end else if(PACKED_INPUT && lane_end) begin
 offset<={offset[4:3]+2'd1,3'b000};
end else offset<=offset+1;
end
for(j=0;j<4;j=j+1) begin
if(run_enable && state[j]==2) begin state[j]<=3;t[j]<=0;end
if(grant[j]) begin
if(t[j]==ks[j]+1) state[j]<=4;
else t[j]<=t[j]+1;
end
if(result_valid[j] && result_ready[j]) begin
state[j]<=0;auto_job[j]<=0;
if(paired[j]) begin state[partner[j]]<=0;is_helper[partner[j]]<=0;auto_job[partner[j]]<=0;end
paired[j]<=0;
end
end
if(split_fire) begin
ks[owner]<=cut;paired[owner]<=1;partner[owner]<=helper;
state[helper]<=2;auto_job[helper]<=0;source[helper]<=source[owner];base[helper]<=cut;ks[helper]<=ks[owner]-cut;is_helper[helper]<=1;paired[helper]<=0;
end
if(grant!=0) rr<=rr+grant_limit;
end
end
endmodule
