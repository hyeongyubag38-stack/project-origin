module origin_multijob_case #(parameter AUTO=0, G=2, PROFILE=0)(input wire clk,output reg done=0);
reg reset=0,cmd_valid=0,data_valid=0;
reg [1:0] cmd_tile=0;
reg [6:0] k_len=0;
reg [63:0] data_in=0;
reg [3:0] result_ready=0;
wire cmd_ready,data_ready,split_valid,split_ready;
wire [1:0] owner,helper;
wire [3:0] result_valid,grant;
wire [511:0] result;
origin_auto_b36 #(G,0) dut(clk,reset,cmd_valid,cmd_tile,k_len,cmd_ready,data_valid,data_in,data_ready,result_valid,result_ready,result,grant,1'b1,AUTO!=0,split_valid,owner,helper,split_ready);
reg [2047:0] payload[0:79];
reg [127:0] expected[0:79];
integer ks[0:79],arrival[0:79],active[0:3];
integer q,i,j,p,x,y,send,recv,phase,wordidx,cycles,contended,splits,latency,maxlat,sumlat,ops,requests,chosen;
reg [3:0] held;
reg [511:0] saved;
initial begin
ops=0;
for(q=0;q<80;q=q+1) begin
ks[q]=q%4==0?64:1+(q*17)%64;
arrival[q]=PROFILE==0?0:q*100;
ops=ops+4*ks[q];payload[q]=0;expected[q]=0;
for(i=0;i<4;i=i+1) for(p=0;p<ks[q];p=p+1) payload[q][8*(64*i+p)+:8]=(q*31+i*23+p*17)%256;
for(i=0;i<2;i=i+1) for(j=0;j<2;j=j+1) for(p=0;p<ks[q];p=p+1) begin
x=$signed(payload[q][8*(64*i+p)+:8]);y=$signed(payload[q][8*(128+64*j+p)+:8]);
expected[q][32*(2*i+j)+:32]=expected[q][32*(2*i+j)+:32]+x*y;
end end
@(negedge clk);reset=1;@(negedge clk);reset=0;
for(i=0;i<4;i=i+1) active[i]=-1;
send=0;recv=0;phase=0;wordidx=0;cycles=0;contended=0;splits=0;sumlat=0;maxlat=0;held=0;
while(recv<80 && cycles<20000) begin
chosen=-1;
for(i=0;i<4;i=i+1) if(chosen<0 && dut.state[i]==0) chosen=i;
cmd_valid=phase==0 && send<80 && cycles>=arrival[send];
if(phase==0 && chosen>=0) cmd_tile=chosen;
if(send<80) begin k_len=ks[send];data_in=payload[send][64*wordidx+:64];end
data_valid=phase==1;
for(i=0;i<4;i=i+1) result_ready[i]=(cycles+i)%7==0;
@(posedge clk);
requests=0;
for(i=0;i<4;i=i+1) begin
if(dut.state[i]==3) requests=requests+1;
if(held[i] && (!result_valid[i] || result[128*i+:128]!==saved[128*i+:128])) $fatal(1,"hold");
if(result_valid[i] && result_ready[i]) begin
if(active[i]<0) $fatal(1,"unexpected output");
if(result[128*i+:128]!==expected[active[i]]) $fatal(1,"matrix mismatch");
latency=cycles+1-arrival[active[i]];sumlat=sumlat+latency;if(latency>maxlat) maxlat=latency;
active[i]=-1;recv=recv+1;
end end
if(requests>G) contended=contended+1;
if($countones(grant)>G) $fatal(1,"bandwidth");
if(split_valid && split_ready) begin
if(!AUTO || G==1 || cmd_valid || dut.loading || active[helper]>=0) $fatal(1,"split guard");
splits=splits+1;
end
held=result_valid & ~result_ready;saved=result;
if(cmd_valid && cmd_ready) begin
if(active[cmd_tile]>=0) $fatal(1,"overwrite");
active[cmd_tile]=send;phase=1;wordidx=0;
end
if(data_valid && data_ready) begin
if(wordidx==31) begin send=send+1;phase=0;wordidx=0;end
else wordidx=wordidx+1;
end
cycles=cycles+1;@(negedge clk);
end
if(recv!=80) $fatal(1,"timeout");
if(AUTO && G>1 && PROFILE==1 && splits==0) $fatal(1,"no adaptive coverage");
$display("PROFILE=%0d GRANTS=%0d AUTO=%0d JOBS=%0d CYCLES=%0d AVG_LAT=%0.2f MAX_LAT=%0d MAC_UTIL=%0.2f%% CONTENTION=%0d SPLITS=%0d PASS",PROFILE,G,AUTO,recv,cycles,1.0*sumlat/80,maxlat,100.0*ops/(16.0*cycles),contended,splits);
done=1;
end
endmodule
module origin_multijob_b36_tb;
reg clk=0;always #5 clk=~clk;
wire [5:0] done;
origin_multijob_case #(0,2,0) a(clk,done[0]);
origin_multijob_case #(1,2,0) b(clk,done[1]);
origin_multijob_case #(0,2,1) c(clk,done[2]);
origin_multijob_case #(1,2,1) d(clk,done[3]);
origin_multijob_case #(0,1,0) e(clk,done[4]);
origin_multijob_case #(1,1,0) f(clk,done[5]);
initial begin wait(&done);$display("ALL MULTIJOB B36 TESTS PASSED");$finish;end
initial begin #250000;$fatal(1,"timeout");end
endmodule
