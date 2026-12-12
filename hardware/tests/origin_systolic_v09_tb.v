 `timescale 1ns/1ps
module origin_systolic_v09_tb;
reg clk=0,reset=0,enable=1;
reg signed [7:0] a0=0,a1=0,b0=0,b1=0;
reg av0=0,av1=0,bv0=0,bv1=0;
wire signed [31:0] c00,c01,c10,c11;
origin_systolic_v09 dut(clk,reset,enable,a0,a1,b0,b1,av0,av1,bv0,bv1,c00,c01,c10,c11);
always #5 clk=~clk;
reg signed [7:0] a[0:1][0:63],b[0:63][0:1];
reg signed [31:0] expected[0:1][0:1];
integer t,i,j,k,n,seed=12345;
task run_tile;
input integer len;
input integer stall;
integer x,y,z,s;
begin
for(x=0;x<2;x=x+1) for(y=0;y<2;y=y+1) begin
expected[x][y]=0;
for(z=0;z<len;z=z+1) expected[x][y]=expected[x][y]+a[x][z]*b[z][y];
end
@(negedge clk);reset=1;enable=1;
@(posedge clk);#1;
if({c00,c01,c10,c11} !== 128'b0) $fatal(1,"Reset failed");
for(s=0;s<len+2;s=s+1) begin
@(negedge clk);reset=0;enable=1;
av0=(s<len);bv0=(s<len);av1=(s>0 && s<=len);bv1=av1;
a0=0;b0=0;a1=0;b1=0;
if(av0) begin a0=a[0][s];b0=b[s][0];end
if(av1) begin a1=a[1][s-1];b1=b[s-1][1];end
if(stall && s==1) begin
enable=0;
@(posedge clk);#1;
@(negedge clk);enable=1;
end
@(posedge clk);#1;
end
if(c00 !== expected[0][0] || c01 !== expected[0][1] || c10 !== expected[1][0] || c11 !== expected[1][1])
$fatal(1,"Tile mismatch K=%0d got %0d %0d %0d %0d",len,c00,c01,c10,c11);
end
endtask
initial begin
a[0][0]=1;a[0][1]=2;a[0][2]=3;
a[1][0]=4;a[1][1]=5;a[1][2]=6;
b[0][0]=7;b[0][1]=8;b[1][0]=9;b[1][1]=10;b[2][0]=11;b[2][1]=12;
run_tile(3,0);
if(c00!==50 || c01!==56 || c10!==122 || c11!==140) $fatal(1,"Known matrix failed");
$display("KNOWN MATRIX: %0d %0d %0d %0d PASS",c00,c01,c10,c11);
for(t=0;t<200;t=t+1) begin
n=1+t%64;
for(k=0;k<n;k=k+1) begin
a[0][k]=$random(seed);a[1][k]=$random(seed);b[k][0]=$random(seed);b[k][1]=$random(seed);
end
run_tile(n,t%2);
end
$display("200 RANDOM TILES / STALL / RESET: PASS");
run_tile(0,0);
$display("EMPTY TILE: PASS");
$display("ALL SYSTOLIC TESTS PASSED");$finish;
end
endmodule
