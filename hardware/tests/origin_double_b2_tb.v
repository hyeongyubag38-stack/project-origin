`timescale 1ns/1ps
module origin_double_b2_tb;
reg clk=0;always #5 clk=~clk;
reg reset=0,cmd_valid=0,data_valid=0,result_ready=0;
reg [1:0] mode;reg [6:0] k_len;reg [63:0] data_in;
wire cmd_ready,data_ready,result_valid;wire [511:0] result;
origin_double_b2 dut(clk,reset,cmd_valid,mode,k_len,cmd_ready,data_valid,data_in,data_ready,result_valid,result_ready,result);
integer received=0,clock_count=0,previous=0,overlap=0;
integer expected[0:31][0:15];
integer q,i,j,p,l,n,m,v,a,b;
function integer operand(input integer job,idx);
begin operand=((job*7+idx*3)%255)-127;end endfunction
always @(posedge clk) begin
if(!reset) begin
clock_count=clock_count+1;
if(data_valid && data_ready && dut.state==2) overlap=overlap+1;
if(result_valid && result_ready) begin
for(integer x=0;x<16;x=x+1)
if($signed(result[32*x+:32])!==expected[received][x]) $fatal(1,"job %0d cell %0d",received,x);
if(received>0 && received<4) $display("RESULT INTERVAL: %0d clocks",clock_count-previous);
previous=clock_count;received=received+1;
end end end
task tick;begin @(posedge clk);#1;@(negedge clk);end endtask
task send_job(input integer job,md,kl);
integer x,y,z,lanes,total,aa,bb,sum,idx;
begin
lanes=md==0?8:4;total=2*lanes*kl;
for(x=0;x<4;x=x+1) for(y=0;y<4;y=y+1) begin
sum=0;
for(z=0;z<kl;z=z+1) begin
aa=md==0?2*x+y/2:x;bb=md==0?2*y+x/2:y;
sum=sum+operand(job,aa*kl+z)*operand(job,(lanes+bb)*kl+z);
end expected[job][4*x+y]=sum;end
mode=md;k_len=kl;cmd_valid=1;#1;
while(!cmd_ready) begin tick;#1;end
tick;cmd_valid=0;
for(idx=0;idx<total;idx=idx+8) begin
for(x=0;x<8;x=x+1) data_in[8*x+:8]=operand(job,idx+x);
data_valid=1;#1;if(!data_ready) $fatal(1,"data not ready");tick;data_valid=0;
end end endtask
initial begin
@(negedge clk);reset=1;tick;reset=0;result_ready=1;
for(q=0;q<4;q=q+1) send_job(q,2,64);
for(q=4;q<24;q=q+1) send_job(q,q%3,1+(q*13)%64);
while(received<24) tick;
result_ready=0;
send_job(24,2,3);send_job(25,0,64);
repeat(100) tick;
if(!result_valid || received!=24) $fatal(1,"output hold");
result_ready=1;
while(received<26) tick;
if(overlap==0) $fatal(1,"no overlap");
$display("26 JOBS / ALL MODES / ORDER / OUTPUT STALL: PASS");
$display("OVERLAPPED INPUT CLOCKS: %0d",overlap);
$display("ALL DOUBLE B2 TESTS PASSED");$finish;
end
initial begin #1000000;$fatal(1,"timeout");end
endmodule
