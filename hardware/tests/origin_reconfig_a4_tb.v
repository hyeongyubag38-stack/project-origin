`timescale 1ns/1ps
module origin_reconfig_a4_tb;
reg clk=0;always #5 clk=~clk;
reg reset=0,enable=0;
reg [1:0] mode;
reg [63:0] shared_a_b;
reg [127:0] independent_a_b;
reg [7:0] shared_valid;
reg [15:0] independent_valid;
wire [511:0] result;
origin_reconfig_a4 dut(clk,reset,enable,mode,shared_a_b,independent_a_b,shared_valid,independent_valid,result);
integer a[0:3][0:63],b[0:63][0:3];
integer ia[0:7][0:63],ib[0:63][0:7];
integer i,j,k,t,n,m,trial,idx,expected;
reg [511:0] saved;
task tick;begin @(posedge clk);#1;@(negedge clk);end endtask
initial begin
@(negedge clk);
for(trial=0;trial<200;trial=trial+1) begin
n=1+($urandom%64);
for(i=0;i<4;i=i+1) for(k=0;k<n;k=k+1) begin a[i][k]=$signed($random)%128;b[k][i]=$signed($random)%128;end
for(i=0;i<8;i=i+1) for(k=0;k<n;k=k+1) begin ia[i][k]=$signed($random)%128;ib[k][i]=$signed($random)%128;end
for(m=0;m<3;m=m+1) begin
mode=m;reset=1;enable=0;shared_valid=0;independent_valid=0;tick;
reset=0;enable=1;
for(t=0;t<n+(m==1?6:2);t=t+1) begin
shared_a_b=0;independent_a_b=0;shared_valid=0;independent_valid=0;
for(i=0;i<4;i=i+1) begin
k=t-(m==1?i:i%2);
if(k>=0 && k<n) begin
shared_a_b[8*i+:8]=a[i][k];shared_a_b[32+8*i+:8]=b[k][i];
shared_valid[i]=1;shared_valid[4+i]=1;
end end
for(i=0;i<8;i=i+1) begin
k=t-(i/2)%2;
if(k>=0 && k<n) begin
independent_a_b[8*i+:8]=ia[i][k];independent_a_b[64+8*i+:8]=ib[k][i];
independent_valid[i]=1;independent_valid[8+i]=1;
end end
if(t%5==0) begin saved=result;enable=0;tick;if(result!==saved) $fatal(1,"stall");enable=1;end
tick;
end
for(i=0;i<4;i=i+1) for(j=0;j<4;j=j+1) begin
expected=0;
for(k=0;k<n;k=k+1) begin
if(m==0) expected=expected+ia[2*i+j/2][k]*ib[k][2*j+i/2];
else expected=expected+a[i][k]*b[k][j];
end
if($signed(result[32*(4*i+j)+:32])!==expected) $fatal(1,"trial=%0d mode=%0d row=%0d col=%0d expected=%0d actual=%0d",trial,m,i,j,expected,$signed(result[32*(4*i+j)+:32]));
end
end end
saved=result;mode=3;tick;if(result!==saved) $fatal(1,"invalid mode");
$display("200 RANDOM CASES / 3 MODES / STALL / RESET: PASS");
$display("INVALID MODE HOLD: PASS");
$display("ALL RECONFIG RTL TESTS PASSED");$finish;
end
endmodule
