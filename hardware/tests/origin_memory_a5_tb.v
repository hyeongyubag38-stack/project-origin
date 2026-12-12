`timescale 1ns/1ps
module origin_memory_a5_tb;
reg clk=0;always #5 clk=~clk;
reg reset=0,start=0,wr_en=0;
reg [9:0] wr_addr;reg [7:0] wr_data;
reg [1:0] mode;reg [6:0] k_len;
wire busy,done,error;wire [31:0] cycles,read_bytes;wire [511:0] result;
origin_memory_a5 dut(clk,reset,start,wr_en,wr_addr,wr_data,mode,k_len,busy,done,error,cycles,read_bytes,result);
integer a[0:7][0:63],b[0:7][0:63];
integer trial,m,n,lanes,i,j,p,expected,waited;
task tick;begin @(posedge clk);#1;@(negedge clk);end endtask
task write_byte(input integer addr,input integer data);begin wr_en=1;wr_addr=addr;wr_data=data;tick;wr_en=0;end endtask
initial begin
@(negedge clk);reset=1;tick;reset=0;
for(trial=0;trial<200;trial=trial+1) begin
n=1+trial%64;
for(m=0;m<3;m=m+1) begin
lanes=m==0?8:4;
for(i=0;i<lanes;i=i+1) for(p=0;p<n;p=p+1) begin
a[i][p]=$signed($random)%128;b[i][p]=$signed($random)%128;
write_byte(64*i+p,a[i][p]);write_byte(64*(lanes+i)+p,b[i][p]);
end
mode=m;k_len=n;start=1;tick;start=0;
if(!busy || error) $fatal(1,"start");
waited=0;
while(!done && waited<80) begin
if(waited==0) begin wr_en=1;wr_addr=0;wr_data=0;end
tick;
if(waited==0 && !error) $fatal(1,"busy write");
wr_en=0;waited=waited+1;
end
if(!done || busy || cycles!=n+(m==1?8:4) || waited!=cycles || read_bytes!=2*lanes*n) $fatal(1,"counter mode=%0d n=%0d cycles=%0d bytes=%0d",m,n,cycles,read_bytes);
for(i=0;i<4;i=i+1) for(j=0;j<4;j=j+1) begin
expected=0;
for(p=0;p<n;p=p+1) begin
if(m==0) expected=expected+a[2*i+j/2][p]*b[2*j+i/2][p];
else expected=expected+a[i][p]*b[j][p];
end
if($signed(result[32*(4*i+j)+:32])!==expected) $fatal(1,"matrix mode=%0d row=%0d col=%0d",m,i,j);
end
tick;if(done) $fatal(1,"done pulse");
end end
mode=3;k_len=1;start=1;tick;if(!error || busy) $fatal(1,"invalid mode");
mode=2;k_len=0;tick;if(!error || busy) $fatal(1,"invalid zero");
k_len=65;tick;if(!error || busy) $fatal(1,"invalid length");
start=0;
$display("200 CASES / 3 MODES / MATRIX / COUNTERS: PASS");
$display("BUSY WRITE / DONE PULSE / INVALID INPUT: PASS");
$display("ALL MEMORY A5 TESTS PASSED");$finish;
end
endmodule
