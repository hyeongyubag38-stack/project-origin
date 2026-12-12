module origin_multi_b35_tb;
reg clk=0;always #5 clk=~clk;
reg reset=0,cmd_valid=0,data_valid=0;
reg [1:0] cmd_tile=0;
reg [6:0] k_len=0;
reg [63:0] data_in=0;
reg [3:0] result_ready=0;
wire cmd_ready,data_ready;
wire [3:0] result_valid,grant;
wire [511:0] result;
origin_multi_b35 dut(clk,reset,cmd_valid,cmd_tile,k_len,cmd_ready,data_valid,data_in,data_ready,result_valid,result_ready,result,grant,1'b1);
reg [2047:0] payload[0:79];
reg [127:0] expected[0:79];
integer ks[0:79],active[0:3];
integer q,i,j,p,x,y,send,recv,phase,wordidx,cycles,contended,parallel,requests,gcount;
reg [3:0] held;
reg [511:0] saved;
initial begin
for(q=0;q<80;q=q+1) begin
ks[q]=q<12?64:1+$urandom%64;payload[q]=0;expected[q]=0;
for(i=0;i<4;i=i+1) for(p=0;p<ks[q];p=p+1) payload[q][8*(64*i+p)+:8]=$urandom;
for(i=0;i<2;i=i+1) for(j=0;j<2;j=j+1) for(p=0;p<ks[q];p=p+1) begin
x=$signed(payload[q][8*(64*i+p)+:8]);y=$signed(payload[q][8*(128+64*j+p)+:8]);
expected[q][32*(2*i+j)+:32]=expected[q][32*(2*i+j)+:32]+x*y;
end
end
@(negedge clk);reset=1;@(negedge clk);reset=0;
for(i=0;i<4;i=i+1) active[i]=-1;
send=0;recv=0;phase=0;wordidx=0;cycles=0;contended=0;parallel=0;held=0;
while(recv<80 && cycles<20000) begin
cmd_valid=phase==0 && send<80;
if(send<80) begin cmd_tile=send%4;k_len=ks[send];data_in=payload[send][64*wordidx+:64];end
data_valid=phase==1;
for(i=0;i<4;i=i+1) result_ready[i]=(cycles+i)%11==0;
@(posedge clk);
requests=0;gcount=0;
for(i=0;i<4;i=i+1) begin
if(dut.state[i]==3) requests=requests+1;
if(grant[i]) gcount=gcount+1;
if(held[i] && (!result_valid[i] || result[128*i+:128]!==saved[128*i+:128])) $fatal(1,"hold");
if(result_valid[i] && result_ready[i]) begin
if(active[i]<0) $fatal(1,"unexpected result");
if(result[128*i+:128]!==expected[active[i]]) $fatal(1,"job %d mismatch",active[i]);
active[i]=-1;recv=recv+1;
end
end
if(gcount>2 || gcount!=(requests>2?2:requests)) $fatal(1,"bandwidth");
if(requests>2) contended=contended+1;
if(gcount==2) parallel=parallel+1;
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
if(recv!=80 || parallel==0) $fatal(1,"timeout or no parallelism");
$display("80 JOBS / FOUR TILES / INDEPENDENT RESULTS / OUTPUT HOLD: PASS");
$display("CONTENDED CLOCKS=%0d TWO-GRANT CLOCKS=%0d TOTAL CLOCKS=%0d",contended,parallel,cycles);
cmd_valid=0;data_valid=0;reset=1;@(negedge clk);reset=0;
if(result_valid!=0 || data_ready) $fatal(1,"reset");
$display("RESET / BANDWIDTH LIMIT: PASS");
$display("ALL MULTI B35 TESTS PASSED");$finish;
end
endmodule
