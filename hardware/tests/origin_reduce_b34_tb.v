module origin_reduce_b34_tb;
reg clk=0;always #5 clk=~clk;
reg reset=0,request_valid=0,result_ready=0;
reg [1:0] owner=0,helper=0;
reg [511:0] accumulators=0;
wire request_ready,result_valid;
wire [127:0] result;
origin_reduce_b34 dut(clk,reset,request_valid,request_ready,owner,helper,accumulators,result_valid,result_ready,result);
integer a,b,n,q,p,x,y;
reg [127:0] expected,saved;
function integer index;
input integer tile,l;
begin index=8*(tile/2)+2*(tile%2)+4*(l/2)+l%2;end
endfunction
task tick;begin @(posedge clk);#1;@(negedge clk);end endtask
initial begin
@(negedge clk);reset=1;tick;reset=0;
for(a=0;a<4;a=a+1) for(b=0;b<4;b=b+1) begin
owner=a;helper=b;#1;
if(request_ready!==((a^b)==1||(a^b)==2)) $fatal(1,"pair");
if(request_ready) for(q=0;q<100;q=q+1) begin
for(p=0;p<16;p=p+1) accumulators[32*p+:32]=$urandom;
if(q==0) begin
accumulators[32*index(a,0)+:32]=32'h7fffffff;
accumulators[32*index(b,0)+:32]=1;
accumulators[32*index(a,1)+:32]=32'h80000000;
accumulators[32*index(b,1)+:32]=32'hffffffff;
end
for(n=0;n<4;n=n+1) begin
x=index(a,n);y=index(b,n);
expected[32*n+:32]=accumulators[32*x+:32]+accumulators[32*y+:32];
end
request_valid=1;result_ready=0;tick;
if(!result_valid || result!==expected) $fatal(1,"sum");
saved=result;
accumulators=~accumulators;#1;
if(request_ready) $fatal(1,"backpressure");
tick;if(!result_valid || result!==saved) $fatal(1,"hold");
request_valid=0;result_ready=1;tick;
if(result_valid) $fatal(1,"consume");
result_ready=0;
end
else begin request_valid=1;tick;if(result_valid) $fatal(1,"invalid accepted");request_valid=0;end
end
$display("800 CASES / 8 ORDERED ADJACENT PAIRS / INT32 WRAP: PASS");
$display("INVALID PAIRS / BACKPRESSURE / RESULT HOLD: PASS");
owner=0;helper=1;request_valid=1;tick;
result_ready=1;accumulators=0;tick;
if(!result_valid || result!==0) $fatal(1,"replace");
reset=1;tick;if(result_valid || result!==0) $fatal(1,"reset");
$display("SIMULTANEOUS CONSUME AND REPLACE / RESET: PASS");
$display("ALL REDUCTION B34 TESTS PASSED");$finish;
end
endmodule
