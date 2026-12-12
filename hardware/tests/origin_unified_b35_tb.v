module origin_unified_b35_tb;
reg clk=0;always #5 clk=~clk;
reg reset=0,cmd_valid=0,data_valid=0,release_jobs=0,split_valid=0;
reg [1:0] cmd_tile=0,owner=0,helper=1;
reg [6:0] k_len=64;
reg [63:0] data_in=0;
reg [3:0] result_ready=0;
wire cmd_ready,data_ready,split_ready;
wire [3:0] result_valid,grant;
wire [511:0] result;
origin_unified_b35 #(2,1) dut(clk,reset,cmd_valid,cmd_tile,k_len,cmd_ready,data_valid,data_in,data_ready,result_valid,result_ready,result,grant,release_jobs,split_valid,owner,helper,split_ready);
reg [2047:0] payload[0:3];
reg [127:0] expected[0:3];
reg [511:0] saved;
integer q,i,j,p,n,w,x,y,other,cycles,contended,words,accepted;
task tick;begin @(posedge clk);#1;@(negedge clk);end endtask
task load_job(input integer tile,input integer k);
begin
cmd_tile=tile;k_len=k;cmd_valid=1;#1;if(!cmd_ready) $fatal(1,"cmd");tick;cmd_valid=0;
for(w=0;w<32;w=w+1) begin data_valid=1;data_in=payload[tile][64*w+:64];#1;if(!data_ready) $fatal(1,"data");tick;words=words+1;end
data_valid=0;
end endtask
initial begin
@(negedge clk);reset=1;tick;reset=0;words=0;accepted=0;contended=0;
for(q=0;q<100;q=q+1) begin
owner=q%4;helper=owner^(q%2?2:1);other=owner^3;
for(n=0;n<4;n=n+1) begin
payload[n]=0;expected[n]=0;
for(i=0;i<4;i=i+1) for(p=0;p<64;p=p+1) payload[n][8*(64*i+p)+:8]=$urandom;
for(i=0;i<2;i=i+1) for(j=0;j<2;j=j+1) for(p=0;p<64;p=p+1) begin
x=$signed(payload[n][8*(64*i+p)+:8]);y=$signed(payload[n][8*(128+64*j+p)+:8]);
expected[n][32*(2*i+j)+:32]=expected[n][32*(2*i+j)+:32]+x*y;
end end
load_job(owner,64);load_job(other,64);
release_jobs=1;tick;release_jobs=0;tick;
repeat(5+q%12) tick;
split_valid=1;#1;if(!split_ready) $fatal(1,"split rejected");tick;split_valid=0;accepted=accepted+1;
#1;if(split_ready) $fatal(1,"duplicate split");
cmd_tile=helper;k_len=64;cmd_valid=1;#1;if(cmd_ready) $fatal(1,"helper overwrite");cmd_valid=0;
cycles=0;
while(!(result_valid[owner] && result_valid[other]) && cycles<200) begin
if(result_valid[helper]) $fatal(1,"helper result");
if(dut.state[owner]==3 && dut.state[helper]==3 && dut.state[other]==3) contended=contended+1;
if($countones(grant)>2) $fatal(1,"bandwidth");
tick;cycles=cycles+1;
end
if(cycles>=200 || result[128*owner+:128]!==expected[owner] || result[128*other+:128]!==expected[other]) $fatal(1,"matrix q=%d",q);
saved=result;repeat(4) tick;
if(result!==saved || !result_valid[owner] || !result_valid[other]) $fatal(1,"hold");
result_ready=1<<other;tick;result_ready=0;
if(!result_valid[owner]) $fatal(1,"independent consume");
result_ready=1<<owner;tick;result_ready=0;
if(result_valid!=0 || dut.state[helper]!=0 || dut.state[owner]!=0) $fatal(1,"release");
end
if(words!=6400 || accepted!=100 || contended==0) $fatal(1,"coverage");
$display("100 SHARED SPLITS / CONCURRENT INDEPENDENT JOBS / RESULTS / HOLD: PASS");
$display("HOST WORDS=%0d SPLITS=%0d CONTENDED CLOCKS=%0d",words,accepted,contended);
$display("HELPER RESERVATION / INDEPENDENT CONSUME / RELEASE: PASS");
$display("ALL UNIFIED B35 TESTS PASSED");$finish;
end
endmodule
