`timescale 1ns/1ps
module origin_memory_v10_tb;
reg clk=0,reset=0,start=0,wr_en=0,wr_bank=0;
reg [6:0] wr_addr=0,k_len=0;
reg signed [7:0] wr_data=0;
wire busy,done,error;
wire [31:0] cycles;
wire signed [31:0] c00,c01,c10,c11;
origin_memory_v10 dut(clk,reset,start,wr_en,wr_bank,wr_addr,wr_data,k_len,busy,done,error,cycles,c00,c01,c10,c11);
always #5 clk=~clk;
reg signed [7:0] a[0:1][0:63],b[0:1][0:63];
reg signed [31:0] e[0:1][0:1];
integer n,i,j,z,trial,seed=12345;
task write_byte;
input bank;input [6:0] addr;input signed [7:0] data;
begin @(negedge clk);wr_en=1;wr_bank=bank;wr_addr=addr;wr_data=data;
@(posedge clk);#1;end
endtask
task run_tile;
input integer len;
integer x,y,p,waited;
begin
for(x=0;x<2;x=x+1) for(p=0;p<len;p=p+1) begin
write_byte(0,64*x+p,a[x][p]);write_byte(1,64*x+p,b[x][p]);end
for(x=0;x<2;x=x+1) for(y=0;y<2;y=y+1) begin
e[x][y]=0;for(p=0;p<len;p=p+1)e[x][y]=e[x][y]+a[x][p]*b[y][p];end
@(negedge clk);wr_en=0;start=1;k_len=len;
@(posedge clk);#1;if(!busy || error) $fatal(1,"Start failed");
@(negedge clk);start=0;
waited=0;
while(!done && waited<70) begin @(posedge clk);#1;waited=waited+1;end
if(!done || busy || cycles!==(len==0?1:len+3) || waited!=cycles) $fatal(1,"Timing K=%0d cycles=%0d waited=%0d",len,cycles,waited);
if(c00!==e[0][0] || c01!==e[0][1] || c10!==e[1][0] || c11!==e[1][1]) $fatal(1,"Result K=%0d got %0d %0d %0d %0d",len,c00,c01,c10,c11);
end
endtask
initial begin
@(negedge clk);reset=1;@(posedge clk);#1;@(negedge clk);reset=0;
a[0][0]=1;a[0][1]=2;a[0][2]=3;a[1][0]=4;a[1][1]=5;a[1][2]=6;
b[0][0]=7;b[0][1]=9;b[0][2]=11;b[1][0]=8;b[1][1]=10;b[1][2]=12;
run_tile(3);
if(c00!==58 || c01!==64 || c10!==139 || c11!==154) $fatal(1,"Known matrix");
$display("KNOWN MATRIX: %0d %0d %0d %0d CLOCKS=%0d PASS",c00,c01,c10,c11,cycles);
for(trial=0;trial<200;trial=trial+1) begin
n=1+trial%64;
for(i=0;i<2;i=i+1)for(z=0;z<n;z=z+1)begin a[i][z]=$random(seed);b[i][z]=$random(seed);end
run_tile(n);
end
$display("200 RANDOM TILES / CLOCK COUNTS: PASS");
run_tile(0);$display("EMPTY TILE: PASS");
@(negedge clk);start=1;k_len=65;@(posedge clk);#1;if(!error || busy) $fatal(1,"Invalid K");
@(negedge clk);start=0;
$display("INVALID K: PASS");
$display("ALL MEMORY CONTROLLER TESTS PASSED");$finish;
end
endmodule
