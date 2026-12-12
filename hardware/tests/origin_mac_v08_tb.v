 `timescale 1ns/1ps
module origin_mac_v08_tb;
reg clk=0,reset=0,enable=0;
reg signed [7:0] a=0,b=0;
wire signed [31:0] accumulator;
origin_mac_v08 dut(clk,reset,enable,a,b,accumulator);
always #5 clk=~clk;
task tick;
input signed [7:0] x,y;
input en,rst;
input signed [31:0] expected;
begin
@(negedge clk); a=x;b=y;enable=en;reset=rst;
@(posedge clk); #1;
if(accumulator !== expected) $fatal(1,"Expected %0d got %0d",expected,accumulator);
end
endtask
integer i,seed=12345;
reg signed [31:0] expected;
reg signed [7:0] x,y;
initial begin
tick(0,0,0,1,0);
tick(2,3,1,0,6);tick(4,5,1,0,26);tick(6,7,1,0,68);
tick(-3,4,1,0,56);tick(127,127,0,0,56);tick(127,127,1,1,0);
$display("MAC / SIGN / ENABLE / RESET: PASS");
expected=0;
for(i=0;i<1000;i=i+1) begin
x=$random(seed);y=$random(seed);expected=expected+x*y;
tick(x,y,1,0,expected);
end
$display("1000 RANDOM MACS: PASS");
tick(0,0,0,1,0);expected=0;
for(i=0;i<131072;i=i+1) begin
expected=expected+16384;tick(-128,-128,1,0,expected);
end
if(accumulator !== 32'h80000000) $fatal(1,"Overflow failed");
$display("INT32 OVERFLOW: PASS");
$display("ALL TESTS PASSED");$finish;
end
endmodule
