// REV07: compare cross-mode input prefetch on the identical REV06 workload.
module origin_prefetch_rev07_tb;
parameter PACKED_INPUT=1;
parameter PREFETCH_INPUT=0;
parameter EDGE=0;
reg host_mode;
integer pending_cycles,prefetch_beats_m,prefetch_beats_a,prefetch_cmds,region_wait;
integer coverage_m=0,coverage_a=0,coverage_wait=0;
reg clk=0;always #5 clk=~clk;
reg reset=1,mode_request=0,mode_valid=0,cmd_valid=0,auto_enable=0,data_valid=0;
reg [3:0] requested_mask=15,result_ready=15;
reg [6:0] k_len=1;
reg [4:0] bandwidth=4;
reg [63:0] data_in=0;
wire mode_ready,adaptive_mode,cmd_ready,data_ready,idle,split_fire;
wire [1:0] cmd_tile;
wire [3:0] result_valid;
wire [511:0] result;
origin_top_v1 #(.PACKED_INPUT(PACKED_INPUT),.PREFETCH_INPUT(PREFETCH_INPUT)) dut(clk,reset,mode_request,mode_valid,mode_ready,adaptive_mode,cmd_valid,auto_enable,requested_mask,k_len,bandwidth,cmd_ready,cmd_tile,data_valid,data_in,data_ready,result_valid,result_ready,result,idle,split_fire);
localparam N=EDGE?64:24;
integer lane_beats,source_index,write_index,slot_base;
integer arch,profile,bw,traffic,q,i,j,p,w,x,y,dim,physical_dim,slot,desired,arrival;
integer cycle,received,latency,maxlat,reads,hostbytes,splits,overlap,useful,issued,head,tail;
integer arrivals[0:N-1],dims[0:N-1],lengths[0:N-1];
integer fifo[0:N-1],tilejob[0:3];
reg [511:0] expected[0:N-1];
reg [7:0] bytes[0:511];
integer z,id,lat;
// Exclusive global wall-cycle classes (priority order below) and independent
// overlap/event counters. Measured only by testbench, never DUT resources.
localparam PH_MAC=0, PH_PIPE=1, PH_MEM=2, PH_MODE=3, PH_RESULT=4,
 PH_LOAD=5, PH_GAP=6, PH_PAIR=7, PH_CTRL=8, PH_CMD=9, PH_IDLE=10, PH_OTHER=11;
integer phase[0:11];
integer phys_macs,mac_cycles,step_cycles,mem_cycles,mode_wait,cmd_wait,
 data_accept,data_wait,data_block,result_wait,pair_wait,step_load,
 total_tile_steps,total_tile_denied,total_tile_mac;
integer tile_steps[0:3],tile_macs[0:3],tile_denied[0:3];
integer tile_i,pe_i,pe_tile,mac_now,step_now,denied_now,pair_now,ctrl_now,mem_now;
integer sum_phase,sum_macs,sum_steps,sum_denied,cmd_accepted,expected_host;
integer stress_result_hits=0,stress_gap_hits=0;
reg [3:0] held_valid;
reg [511:0] held_data;
reg held_adaptive;
wire [3:0] active_step=adaptive_mode?dut.grant:dut.men;
wire [15:0] mac_fire;
// Count actual accepted PE MAC enables, not merely tile grants. Clear wins.
genvar pr,pc;
generate for(pr=0;pr<4;pr=pr+1) begin: monitor_rows
 for(pc=0;pc<4;pc=pc+1) begin: monitor_cols
  assign mac_fire[4*pr+pc] = dut.core.rows[pr].cols[pc].run &&
    dut.core.rows[pr].cols[pc].av && dut.core.rows[pr].cols[pc].bv &&
    !dut.core.rows[pr].cols[pc].clear;
 end
end endgenerate
// Change sink readiness only at a falling edge; DUT samples on rising.
always @(negedge clk) begin
 if(reset) result_ready=15;
 else if((traffic==1||traffic==3) && cycle%32<12) result_ready=0;
 else result_ready=15;
end

always @(posedge clk) if(!reset) begin
cycle=cycle+1;
// These assertions check ownership at every cycle, not just final arithmetic.
if((dut.matrix_live & dut.adaptive_live)!==4'b0) $fatal(1,"cross-mode memory ownership collision");
if(adaptive_mode && dut.computing) $fatal(1,"inactive matrix running");
if(!adaptive_mode && (|dut.grant || |dut.sclr)) $fatal(1,"inactive adaptive running");
if(dut.mode_pending) begin
 pending_cycles=pending_cycles+1;
 if(cmd_valid&&cmd_ready) prefetch_cmds=prefetch_cmds+1;
 if(data_valid&&data_ready) begin
  if(dut.input_mode) prefetch_beats_a=prefetch_beats_a+1;
  else prefetch_beats_m=prefetch_beats_m+1;
 end
 if(cmd_valid&&!cmd_ready && (dut.input_mode?(dut.adaptive_allow==0):!dut.matrix_allow[dut.matrix.alloc_slot])) region_wait=region_wait+1;
end
if(data_valid&&data_ready) begin
 if(dut.input_mode && (dut.matrix_live[dut.swa[9:8]] || !dut.adaptive_live[dut.swa[9:8]])) $fatal(1,"unsafe adaptive write");
 if(!dut.input_mode && (dut.adaptive_live[dut.mwa[9:8]] || !dut.matrix_live[dut.mwa[9:8]])) $fatal(1,"unsafe matrix write");
end
if(cmd_valid&&cmd_ready) cmd_accepted=cmd_accepted+1;
// A blocked result must keep its valid bit and its associated data stable
// until the sink accepts it; no mode switch while any result is held.
if(held_valid!=0) begin
 if(held_adaptive!==adaptive_mode) $fatal(1,"held result mode changed");
 if(!held_adaptive) begin
  if(!result_valid[0]||result!==held_data) $fatal(1,"held matrix result changed");
 end else begin
  for(tile_i=0;tile_i<4;tile_i=tile_i+1)
   if(held_valid[tile_i]&&(!result_valid[tile_i]||
    result[128*tile_i+:128]!==held_data[128*tile_i+:128]))
     $fatal(1,"held adaptive result changed");
 end
end
held_valid=result_valid&~result_ready;held_data=result;held_adaptive=adaptive_mode;
// Snapshot pre-edge activity; all DUT state is updated nonblocking.
mac_now=0; step_now=0; denied_now=0; pair_now=0; ctrl_now=0; mem_now=0;
for(pe_i=0;pe_i<16;pe_i=pe_i+1) begin
 if(mac_fire[pe_i]) begin
  mac_now=mac_now+1;
  pe_tile=2*(pe_i/8)+(pe_i%4)/2;
  tile_macs[pe_tile]=tile_macs[pe_tile]+1;
 end
end
for(tile_i=0;tile_i<4;tile_i=tile_i+1) begin
 if(active_step[tile_i] && dut.ct) begin
  tile_steps[tile_i]=tile_steps[tile_i]+1; step_now=step_now+1;
 end
 if(adaptive_mode) begin
  if(dut.scheduler.state[tile_i]==3 && !dut.grant[tile_i]) begin
   tile_denied[tile_i]=tile_denied[tile_i]+1; denied_now=denied_now+1;
  end
  if(dut.scheduler.state[tile_i]==4 && !dut.scheduler.is_helper[tile_i] &&
     dut.scheduler.paired[tile_i] &&
     dut.scheduler.state[dut.scheduler.partner[tile_i]]!=4) pair_now=1;
  if(dut.scheduler.state[tile_i]==2) ctrl_now=1;
 end
end
if(!adaptive_mode) begin
 if(dut.matrix.state==2 && !dut.matrix.advance) mem_now=1;
 if(dut.matrix.launch || dut.matrix.state==1 || dut.matrix.state==3) ctrl_now=1;
end else if(denied_now>0 && step_now==0) mem_now=1;
if((mode_valid&&mode_ready)||split_fire) ctrl_now=1;
phys_macs=phys_macs+mac_now; total_tile_mac=total_tile_mac+mac_now;
total_tile_steps=total_tile_steps+step_now; total_tile_denied=total_tile_denied+denied_now;
if(mac_now>0) mac_cycles=mac_cycles+1;
if(step_now>0) step_cycles=step_cycles+1;
if(mem_now) mem_cycles=mem_cycles+1;
if(mode_valid&&!mode_ready) mode_wait=mode_wait+1;
if(cmd_valid&&!cmd_ready) cmd_wait=cmd_wait+1;
if(data_valid&&data_ready) data_accept=data_accept+1;
if(data_ready&&!data_valid) data_wait=data_wait+1;
if(data_valid&&!data_ready) data_block=data_block+1;
if(|(result_valid & ~result_ready)) result_wait=result_wait+1;
if(pair_now) pair_wait=pair_wait+1;
if(step_now>0&&data_valid&&data_ready) step_load=step_load+1;
// Exclusive accounting: highest-priority observed event for each clock.
// Independent counters above expose overlapping events without double-count.
if(mac_now>0) phase[PH_MAC]=phase[PH_MAC]+1;
else if(step_now>0) phase[PH_PIPE]=phase[PH_PIPE]+1;
else if(mem_now) phase[PH_MEM]=phase[PH_MEM]+1;
else if(mode_valid&&!mode_ready) phase[PH_MODE]=phase[PH_MODE]+1;
else if(|(result_valid & ~result_ready)) phase[PH_RESULT]=phase[PH_RESULT]+1;
else if(data_valid&&data_ready) phase[PH_LOAD]=phase[PH_LOAD]+1;
else if(data_ready&&!data_valid) phase[PH_GAP]=phase[PH_GAP]+1;
else if(pair_now) phase[PH_PAIR]=phase[PH_PAIR]+1;
else if(ctrl_now||(cmd_valid&&cmd_ready)) phase[PH_CTRL]=phase[PH_CTRL]+1;
else if(cmd_valid&&!cmd_ready) phase[PH_CMD]=phase[PH_CMD]+1;
else if(idle) phase[PH_IDLE]=phase[PH_IDLE]+1;
else phase[PH_OTHER]=phase[PH_OTHER]+1;
if(split_fire) splits=splits+1;
if(data_valid&&data_ready) begin
hostbytes=hostbytes+8;
if(dut.computing||dut.grant!=0) overlap=overlap+1;
end
if(adaptive_mode) reads=reads+$countones(dut.sav)+$countones(dut.sbv);
else if(dut.matrix.state==2) reads=reads+dut.matrix.n;
for(z=0;z<4;z=z+1) if(result_valid[z]&&result_ready[z]) begin
if(adaptive_mode) begin
id=tilejob[z];
if(id<0||result[128*z+:128]!==expected[id][127:0]) $fatal(1,"adaptive result");
tilejob[z]=-1;
end else begin
if(head>=tail) $fatal(1,"unexpected result");
id=fifo[head];head=head+1;
if(result!==expected[id]) $fatal(1,"matrix result");
end
lat=cycle-arrivals[id];latency=latency+lat;if(lat>maxlat) maxlat=lat;
received=received+1;
end
end
function integer operand(input integer job,lane,k,side);
begin operand=((job*19+lane*31+k*7+side*43)%255)-127;end
endfunction
task run_case;
begin
reset=1;cmd_valid=0;data_valid=0;mode_valid=0;
repeat(2) @(negedge clk);
cycle=0;received=0;latency=0;maxlat=0;reads=0;hostbytes=0;splits=0;overlap=0;useful=0;issued=0;head=0;tail=0;
for(i=0;i<4;i=i+1) begin
 tilejob[i]=-1;tile_steps[i]=0;tile_macs[i]=0;tile_denied[i]=0;
end
for(i=0;i<12;i=i+1) phase[i]=0;
phys_macs=0;mac_cycles=0;step_cycles=0;mem_cycles=0;mode_wait=0;cmd_wait=0;
data_accept=0;data_wait=0;data_block=0;result_wait=0;pair_wait=0;step_load=0;
total_tile_steps=0;total_tile_denied=0;total_tile_mac=0;
cmd_accepted=0;expected_host=0;held_valid=0;held_data=0;held_adaptive=0;
host_mode=0;pending_cycles=0;prefetch_beats_m=0;prefetch_beats_a=0;prefetch_cmds=0;region_wait=0;
bandwidth=bw;auto_enable=arch==3;
for(q=0;q<N;q=q+1) begin
dims[q]=(profile==0||profile==4)?4:profile==3?(q%3==0?4:2):profile==6?(q%2==0?4:2):2;
lengths[q]=profile>=4?64-q:profile==0?64:1+(q*17+29)%64;
arrivals[q]=profile==2?q*100:profile==3?q*20:0;
useful=useful+dims[q]*dims[q]*lengths[q];
end
reset=0;
for(q=0;q<N;q=q+1) begin
while(cycle<arrivals[q]) @(negedge clk);
dim=dims[q];k_len=lengths[q];
// A: fixed integrated, B: independent, C: static shape policy, D: adaptive.
desired=(arch==1||arch==3)&&dim==2;
if(host_mode!=desired) begin
mode_request=desired;mode_valid=1;#1;
while(!mode_ready) begin @(negedge clk);#1;end
@(negedge clk);mode_valid=0;host_mode=desired;#1;
if(dut.input_mode!==host_mode) $fatal(1,"mode handshake did not select ingress");
end
physical_dim=desired?2:4;
lane_beats=PACKED_INPUT ? (lengths[q]+7)/8 : 8;
expected_host=expected_host+2*physical_dim*8*lane_beats;
requested_mask=arch==1?0:arch==2?(bw==16?0:bw==8?3:15):15;
expected[q]=0;
for(i=0;i<physical_dim;i=i+1) for(p=0;p<64;p=p+1) begin
bytes[64*i+p]=(i<dim&&p<k_len)?operand(q,i,p,0):0;
bytes[64*physical_dim+64*i+p]=(i<dim&&p<k_len)?operand(q,i,p,1):0;
end
for(i=0;i<physical_dim;i=i+1) for(j=0;j<physical_dim;j=j+1) for(p=0;p<k_len;p=p+1) begin
x=$signed(bytes[64*i+p]);y=$signed(bytes[64*physical_dim+64*j+p]);
expected[q][32*(physical_dim*i+j)+:32]=expected[q][32*(physical_dim*i+j)+:32]+x*y;
end
cmd_valid=1;#1;while(!cmd_ready) begin @(negedge clk);#1;end
if(desired) begin slot=cmd_tile;if(tilejob[slot]!=-1) $fatal(1,"slot busy");tilejob[slot]=q;slot_base=256*slot;end
else begin fifo[tail]=q;tail=tail+1;slot_base=512*dut.matrix.alloc_slot;end
issued=issued+1;
@(negedge clk);cmd_valid=0;
for(w=0;w<2*physical_dim*lane_beats;w=w+1) begin
source_index=64*(w/lane_beats)+8*(w%lane_beats);
// Poison even within transmitted padding; the DUT must read only k<K.
for(i=0;i<8;i=i+1) data_in[8*i+:8]=(EDGE && (source_index+i)%64>=lengths[q])?8'hD7:bytes[source_index+i];
// Inject a one-clock host gap every fourth beat only in traffic=2.
if((traffic==2||traffic==3) && w%4==3) begin data_valid=0; @(negedge clk); end
data_valid=1;#1;if(!data_ready) $fatal(1,"early data-ready drop K=%0d beat=%0d",lengths[q],w);
write_index=slot_base+source_index;
if((desired?dut.swa:dut.mwa)!==write_index[9:0]) $fatal(1,"write address K=%0d beat=%0d expected=%0d", lengths[q],w,write_index);
@(negedge clk);
end
data_valid=0;#1;
if(data_ready!==1'b0) $fatal(1,"late data-ready drop K=%0d",lengths[q]);
end
while(!idle||received<N) @(negedge clk);
if(received!=N||issued!=N) $fatal(1,"job count");
sum_phase=0;sum_macs=0;sum_steps=0;sum_denied=0;
for(i=0;i<12;i=i+1) sum_phase=sum_phase+phase[i];
for(i=0;i<4;i=i+1) begin
 sum_macs=sum_macs+tile_macs[i];sum_steps=sum_steps+tile_steps[i];
 sum_denied=sum_denied+tile_denied[i];
 if(tile_macs[i]>4*tile_steps[i] || tile_steps[i]+tile_denied[i]>cycle)
  $fatal(1,"tile accounting T=%0d",i);
end
if(sum_phase!=cycle || sum_macs!=phys_macs || sum_macs!=total_tile_mac ||
 sum_steps!=total_tile_steps || sum_denied!=total_tile_denied ||
 phys_macs<useful || phys_macs>16*cycle || mac_cycles>step_cycles ||
 hostbytes!=8*data_accept || hostbytes!=expected_host || cmd_accepted!=N || phase[PH_MAC]!=mac_cycles ||
 phase[PH_MAC]+phase[PH_PIPE]!=step_cycles)
 $fatal(1,"profile accounting T=%0d P=%0d BW=%0d ARCH=%0d CYCLES=%0d SUM=%0d MAC=%0d USEFUL=%0d",traffic,profile,bw,arch,cycle,sum_phase,phys_macs,useful);
if(traffic==0&&(result_wait!=0||data_block!=0)) $fatal(1,"unexpected baseline backpressure");
if((traffic==2||traffic==3)&&data_wait==0) $fatal(1,"missing injected input gap");
if(traffic==1&&result_wait>0) stress_result_hits=stress_result_hits+1;
if(traffic==2&&data_wait>0) stress_gap_hits=stress_gap_hits+1;
if(!PREFETCH_INPUT && (pending_cycles!=0||prefetch_cmds!=0||prefetch_beats_a!=0||prefetch_beats_m!=0)) $fatal(1,"legacy prefetch active");
coverage_m=coverage_m+prefetch_beats_m;coverage_a=coverage_a+prefetch_beats_a;coverage_wait=coverage_wait+region_wait;
$display("PREFETCH PENDING=%0d CMD=%0d MATRIX_BEATS=%0d ADAPTIVE_BEATS=%0d REGION_WAIT=%0d",pending_cycles,prefetch_cmds,prefetch_beats_m,prefetch_beats_a,region_wait);
$display("PROFILE T=%0d P=%0d BW=%0d ARCH=%0d CYCLES=%0d USEFUL_MAC=%0d PHYS_MAC=%0d USEFUL_UTIL=%0.2f PHYS_UTIL=%0.2f",traffic,profile,bw,arch,cycle,useful,phys_macs,100.0*useful/(16.0*cycle),100.0*phys_macs/(16.0*cycle));
$display("PHASE MAC=%0d PIPE=%0d MEM=%0d MODE=%0d RESULT=%0d LOAD=%0d GAP=%0d PAIR=%0d CTRL=%0d CMD=%0d IDLE=%0d OTHER=%0d SUM=%0d",phase[0],phase[1],phase[2],phase[3],phase[4],phase[5],phase[6],phase[7],phase[8],phase[9],phase[10],phase[11],sum_phase);
$display("OVERLAP STEP=%0d MAC=%0d MEM=%0d MODE_WAIT=%0d CMD_WAIT=%0d DATA_ACCEPT=%0d DATA_WAIT=%0d DATA_BLOCK=%0d RESULT_WAIT=%0d PAIR_WAIT=%0d STEP_LOAD=%0d DENIED_TILE_CYC=%0d",step_cycles,mac_cycles,mem_cycles,mode_wait,cmd_wait,data_accept,data_wait,data_block,result_wait,pair_wait,step_load,total_tile_denied);
$display("TILE_STEPS=%0d,%0d,%0d,%0d TILE_MACS=%0d,%0d,%0d,%0d TILE_DENIED=%0d,%0d,%0d,%0d",tile_steps[0],tile_steps[1],tile_steps[2],tile_steps[3],tile_macs[0],tile_macs[1],tile_macs[2],tile_macs[3],tile_denied[0],tile_denied[1],tile_denied[2],tile_denied[3]);
$display("PROFILE_ACCOUNTING=OK");
$display("BENCH T=%0d P=%0d BW=%0d ARCH=%0d CYCLES=%0d AVG_LAT=%0.2f MAX_LAT=%0d UTIL=%0.2f READS=%0d HOST=%0d SPLITS=%0d OVERLAP=%0d",traffic,profile,bw,arch,cycle,1.0*latency/N,maxlat,100.0*useful/(16.0*cycle),reads,hostbytes,splits,overlap);
end
endtask
// Abort a partial load in both modes. No command/result may leak across reset.
task reset_partial(input integer mode);
begin
 reset=1; cmd_valid=0; data_valid=0; mode_valid=0; traffic=0;
 repeat(2) @(negedge clk); held_valid=0; reset=0;
 if(mode) begin
  mode_request=1;mode_valid=1;#1;if(!mode_ready) $fatal(1,"reset mode ready");
  @(negedge clk);mode_valid=0;
 end
 bandwidth=16;k_len=17;auto_enable=1;requested_mask=15;
 data_valid=1;#1;if(data_ready!==0) $fatal(1,"unsolicited data accepted");
 data_valid=0;cmd_valid=1;#1;if(!cmd_ready) $fatal(1,"reset cmd ready");
 @(negedge clk);cmd_valid=0;data_valid=1;data_in=64'hDEADBEEFCAFEBABE;
 repeat(2) begin #1;if(!data_ready) $fatal(1,"partial load ready");@(negedge clk);end
 data_valid=0;reset=1;repeat(2) @(negedge clk);#1;
 if(data_ready!==0 || result_valid!==0 || idle!==1 || adaptive_mode!==0) $fatal(1,"partial reset recovery");
 $display("PARTIAL_RESET_PASS MODE=%0d",mode);
end
endtask
// Abort an early cross-mode load while the original K64 matrix is still live.
task reset_pending;
integer u;
begin
 reset=1;cmd_valid=0;data_valid=0;mode_valid=0;traffic=0;
 repeat(2) @(negedge clk);held_valid=0;reset=0;
 bandwidth=16;k_len=64;auto_enable=1;requested_mask=15;
 cmd_valid=1;#1;if(!cmd_ready) $fatal(1,"initial matrix cmd");
 @(negedge clk);cmd_valid=0;data_valid=1;data_in=64'h0102030405060708;
 for(u=0;u<64;u=u+1) begin #1;if(!data_ready) $fatal(1,"initial matrix load");@(negedge clk);end
 data_valid=0;mode_request=1;mode_valid=1;#1;if(!mode_ready) $fatal(1,"early mode ack");
 @(negedge clk);mode_valid=0;k_len=17;cmd_valid=1;#1;
 if(!cmd_ready||!dut.mode_pending||adaptive_mode!==0||cmd_tile<2) $fatal(1,"prefetch should reserve non-overlapping slot");
 @(negedge clk);cmd_valid=0;data_valid=1;data_in=64'h0123456789ABCDEF;
 repeat(2) begin #1;if(!data_ready||!dut.mode_pending) $fatal(1,"pending load");@(negedge clk);end
 data_valid=0;reset=1;repeat(2) @(negedge clk);#1;
 if(data_ready!==0 || result_valid!==0 || idle!==1 || adaptive_mode!==0 || dut.input_mode!==0 || dut.matrix_live!==0 || dut.adaptive_live!==0) $fatal(1,"pending reset recovery");
 $display("PENDING_RESET_PASS");
end
endtask
// Both matrix slots live: an early adaptive command must wait, never overwrite.
task reset_full_regions;
integer a,u;
begin
 reset=1;cmd_valid=0;data_valid=0;mode_valid=0;traffic=0;
 repeat(2) @(negedge clk);held_valid=0;reset=0;
 bandwidth=4;auto_enable=1;requested_mask=15;
 for(a=0;a<2;a=a+1) begin
  k_len=(a==0)?64:1;cmd_valid=1;#1;if(!cmd_ready) $fatal(1,"full-region matrix cmd");
  @(negedge clk);cmd_valid=0;data_valid=1;data_in=64'h123456789ABCDEF0;
  for(u=0;u<((a==0)?64:8);u=u+1) begin #1;if(!data_ready) $fatal(1,"full-region matrix load");@(negedge clk);end
  data_valid=0;
 end
 mode_request=1;mode_valid=1;#1;if(!mode_ready||dut.matrix_live!==4'b1111) $fatal(1,"both matrix slots must be live");
 @(negedge clk);mode_valid=0;k_len=1;cmd_valid=1;#1;
 if(cmd_ready!==0||dut.adaptive_allow!==0||!dut.mode_pending) $fatal(1,"overlapping slot must be rejected");
 @(negedge clk);cmd_valid=0;reset=1;repeat(2) @(negedge clk);#1;
 if(!idle||dut.matrix_live!==0||dut.adaptive_live!==0||dut.mode_pending!==0) $fatal(1,"full-region reset");
 $display("FULL_REGION_BLOCK_PASS");
end
endtask
initial begin
@(negedge clk);
traffic=0;
if(EDGE) begin
 reset_partial(0); reset_partial(1); if(PREFETCH_INPUT) begin reset_pending;reset_full_regions;end
 // Descending K forces reuse of slots previously holding larger operands.
 arch=3;for(profile=4;profile<=6;profile=profile+1)
  for(bw=4;bw<=16;bw=bw*2) run_case;
 profile=6;traffic=3;for(bw=4;bw<=16;bw=bw*2) run_case;
 if(PREFETCH_INPUT&&(coverage_m==0||coverage_a==0)) $fatal(1,"missing cross-mode coverage");
 $display("PREFETCH_COVERAGE MATRIX_BEATS=%0d ADAPTIVE_BEATS=%0d REGION_WAIT=%0d",coverage_m,coverage_a,coverage_wait);
 $display("REV07 EDGE PASS 12 CONFIGURATIONS / 768 JOBS / ALL K AND ALTERNATING MODES");$finish;
end
for(profile=0;profile<4;profile=profile+1)
for(bw=4;bw<=16;bw=bw*2)
for(arch=0;arch<4;arch=arch+1) run_case;
// Traffic stress: mixed shapes, all bandwidths and policies, independent
// output stalls and input gaps (12 configurations each).
profile=3;
for(traffic=1;traffic<=2;traffic=traffic+1)
 for(bw=4;bw<=16;bw=bw*2)
  for(arch=0;arch<4;arch=arch+1) run_case;
if(stress_result_hits==0||stress_gap_hits!=12) $fatal(1,"stress coverage");
$display("STRESS_COVERAGE RESULT_STALL_CASES=%0d INPUT_GAP_CASES=%0d",stress_result_hits,stress_gap_hits);
if(PREFETCH_INPUT&&(coverage_m==0||coverage_a==0)) $fatal(1,"missing cross-mode coverage");
$display("PREFETCH_COVERAGE MATRIX_BEATS=%0d ADAPTIVE_BEATS=%0d REGION_WAIT=%0d",coverage_m,coverage_a,coverage_wait);
$display("REV07 PROFILE PASS 72 CONFIGURATIONS / 1728 JOBS / EXACT MATRIX RESULTS PREFETCH=%0d",PREFETCH_INPUT);$finish;
end
initial begin #40000000;$fatal(1,"timeout");end
endmodule
