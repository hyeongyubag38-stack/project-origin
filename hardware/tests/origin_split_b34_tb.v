module origin_split_b34_tb;
reg clk=0;always #5 clk=~clk;
reg reset=0,start=0,split=0,result_ready=0;
reg [6:0] k_len=0;
reg [2047:0] operands=0;
wire busy,result_valid;
wire [127:0] result;
origin_split_b34 dut(clk,reset,start,split,k_len,operands,busy,result_valid,result_ready,result);
integer q,k,i,j,p,t,when_split,cycles,split_count;
integer a[0:1][0:63],b[0:1][0:63];
reg [127:0] expected,saved;
task tick;begin @(posedge clk);#1;@(negedge clk);end endtask
initial begin
@(negedge clk);reset=1;tick;reset=0;split_count=0;
for(q=0;q<500;q=q+1) begin
k=1+$urandom%64;k_len=k;operands=0;expected=0;
for(i=0;i<2;i=i+1) for(p=0;p<k;p=p+1) begin
a[i][p]=$signed($urandom%256)-128;b[i][p]=$signed($urandom%256)-128;
operands[8*(64*i+p)+:8]=a[i][p];
operands[8*(128+64*i+p)+:8]=b[i][p];
end
for(i=0;i<2;i=i+1) for(j=0;j<2;j=j+1)
for(p=0;p<k;p=p+1) expected[32*(2*i+j)+:32]=expected[32*(2*i+j)+:32]+a[i][p]*b[j][p];
when_split=q%3==0?100:$urandom%k;
start=1;tick;start=0;tick;
cycles=0;
while(!result_valid && cycles<100) begin
split=cycles==when_split;tick;cycles=cycles+1;
end
split=0;
if(!result_valid || result!==expected) $fatal(1,"case=%d K=%d split=%d got=%h expected=%h",q,k,when_split,result,expected);
if(dut.divided) split_count=split_count+1;
saved=result;repeat(3) tick;
if(!result_valid || result!==saved || !busy) $fatal(1,"hold");
result_ready=1;tick;result_ready=0;
if(busy || result_valid) $fatal(1,"consume");
end
if(split_count==0) $fatal(1,"no splits");
$display("500 RANDOM MATRICES / DYNAMIC SPLIT / UNSPLIT / RESULT HOLD: PASS; SPLITS=%0d",split_count);
k_len=0;start=1;tick;start=0;if(busy) $fatal(1,"invalid K");
k_len=64;start=1;tick;start=0;tick;repeat(5) tick;split=1;tick;split=0;reset=1;tick;reset=0;
if(busy || result_valid) $fatal(1,"reset");
$display("INVALID K / MID-JOB RESET: PASS");
$display("ALL SPLIT B34 RTL TESTS PASSED");$finish;
end
endmodule
