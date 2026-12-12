module origin_memory_b35_tb;
reg clk=0;always #5 clk=~clk;
reg reset=0,cmd_valid=0,data_valid=0,split=0,result_ready=0;
reg [6:0] k_len=0;
reg [63:0] data_in=0;
wire cmd_ready,data_ready,result_valid;
wire [127:0] result;
origin_memory_b35 dut(clk,reset,cmd_valid,k_len,cmd_ready,data_valid,data_in,data_ready,split,result_valid,result_ready,result);
reg [2047:0] payload[0:39];
reg [127:0] expected[0:39];
integer ks[0:39];
integer q,i,j,p,x,y,send,recv,wordidx,cycles,overlap,phase,splits;
reg [127:0] saved;
reg held;
initial begin
for(q=0;q<40;q=q+1) begin
ks[q]=q<8?64:1+$urandom%64;payload[q]=0;expected[q]=0;
for(i=0;i<4;i=i+1) for(p=0;p<ks[q];p=p+1)
payload[q][8*(64*i+p)+:8]=$urandom;
for(i=0;i<2;i=i+1) for(j=0;j<2;j=j+1) for(p=0;p<ks[q];p=p+1) begin
x=$signed(payload[q][8*(64*i+p)+:8]);y=$signed(payload[q][8*(128+64*j+p)+:8]);
expected[q][32*(2*i+j)+:32]=expected[q][32*(2*i+j)+:32]+x*y;
end
end
@(negedge clk);reset=1;@(negedge clk);reset=0;
send=0;recv=0;wordidx=0;phase=0;cycles=0;overlap=0;splits=0;held=0;
while(recv<40 && cycles<10000) begin
cmd_valid=phase==0 && send<40;
if(send<40) k_len=ks[send];
data_valid=phase==1;
if(send<40) data_in=payload[send][64*wordidx+:64];
split=1;
result_ready=cycles%7==0;
@(posedge clk);
if(held && (!result_valid || result!==saved)) $fatal(1,"result hold");
held=result_valid && !result_ready;saved=result;
if(cmd_valid && cmd_ready) begin phase=1;wordidx=0;end
if(data_valid && data_ready) begin
if(dut.busy) overlap=overlap+1;
if(wordidx==31) begin send=send+1;phase=0;wordidx=0;end
else wordidx=wordidx+1;
end
if(result_valid && result_ready) begin
if(result!==expected[recv]) $fatal(1,"job %d got %h expected %h",recv,result,expected[recv]);
if(dut.core.divided) splits=splits+1;
recv=recv+1;
end
cycles=cycles+1;
@(negedge clk);
end
if(recv!=40 || overlap==0 || splits==0) $fatal(1,"timeout or no overlap");
$display("40 QUEUED JOBS / FIFO ORDER / SPLIT / OUTPUT HOLD: PASS");
$display("OVERLAPPED INPUT CLOCKS=%0d SPLIT JOBS=%0d TOTAL CLOCKS=%0d",overlap,splits,cycles);
cmd_valid=1;k_len=0;data_valid=0;#1;if(cmd_ready) $fatal(1,"invalid K");
reset=1;@(negedge clk);reset=0;cmd_valid=0;
if(result_valid || data_ready) $fatal(1,"reset");
$display("INVALID K / RESET: PASS");
$display("ALL MEMORY B35 TESTS PASSED");$finish;
end
endmodule
