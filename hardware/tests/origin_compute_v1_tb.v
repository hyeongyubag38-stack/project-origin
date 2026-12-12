module origin_compute_v1_tb;
reg clk=0;always #5 clk=~clk;
reg reset=1,start=0,auto_mode=0;
reg [3:0] requested_mask=0;
reg [6:0] k_len=1;
reg [4:0] bandwidth=8;
reg [2047:0] a_matrix=0,b_matrix=0;
wire busy,done,error;
wire [3:0] links;
wire [511:0] result;
origin_compute_v1 dut(clk,reset,start,auto_mode,requested_mask,k_len,bandwidth,a_matrix,b_matrix,busy,done,error,links,result);
integer masks[0:7];
integer q,m,i,j,p,k,x,y,cycles;
reg [511:0] expected;
task run_case;
begin
a_matrix=0;b_matrix=0;expected=0;
for(i=0;i<4;i=i+1) for(p=0;p<k_len;p=p+1) begin
a_matrix[8*(64*i+p)+:8]=$random;
b_matrix[8*(64*i+p)+:8]=$random;
end
for(i=0;i<4;i=i+1) for(j=0;j<4;j=j+1) for(p=0;p<k_len;p=p+1) begin
x=$signed(a_matrix[8*(64*i+p)+:8]);y=$signed(b_matrix[8*(64*j+p)+:8]);
expected[32*(4*i+j)+:32]=expected[32*(4*i+j)+:32]+x*y;
end
start=1;@(negedge clk);start=0;
cycles=0;
while(!done&&!error&&cycles<80) begin @(negedge clk);cycles=cycles+1;end
if(!done||error||result!==expected) $fatal(1,"matrix mismatch mask=%0d K=%0d",links,k_len);
if(!auto_mode&&links!=requested_mask) $fatal(1,"mask mismatch");
@(negedge clk);if(done||busy) $fatal(1,"done pulse");
end
endtask
initial begin
masks[0]=0;masks[1]=1;masks[2]=2;masks[3]=3;masks[4]=4;masks[5]=8;masks[6]=12;masks[7]=15;
@(negedge clk);reset=0;
for(m=0;m<8;m=m+1) for(q=0;q<100;q=q+1) begin
requested_mask=masks[m];k_len=1+(q%64);run_case;
end
$display("800 MATRIX CASES / 8 MANUAL MASKS: PASS");
auto_mode=1;
for(q=0;q<200;q=q+1) begin k_len=1+(q%64);bandwidth=1+(q%16);run_case;end
k_len=64;bandwidth=4;run_case;if(links!=15) $fatal(1,"low BW");
bandwidth=16;run_case;if(links!=0) $fatal(1,"high BW");
$display("202 AUTO SELECT / MATRIX CASES: PASS");
auto_mode=0;requested_mask=7;start=1;@(negedge clk);start=0;@(negedge clk);
if(!error||busy||done) $fatal(1,"invalid mask");
requested_mask=0;k_len=0;start=1;@(negedge clk);start=0;@(negedge clk);
if(!error||busy||done) $fatal(1,"invalid K");
k_len=64;start=1;@(negedge clk);start=0;repeat(5) @(negedge clk);
reset=1;@(negedge clk);reset=0;if(busy||done||result!=0) $fatal(1,"reset");
run_case;
$display("INVALID INPUT / MID-JOB RESET / RECOVERY: PASS");
$display("ALL COMPUTE V1 RTL TESTS PASSED");$finish;
end
endmodule
