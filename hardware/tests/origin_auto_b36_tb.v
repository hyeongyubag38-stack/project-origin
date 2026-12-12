module origin_auto_case #(parameter G=2, parameter AUTO=1)(input wire clk,output reg done=0,output integer long_cycles=0);
reg reset=0,cmd_valid=0,data_valid=0,release_jobs=0;
reg [1:0] cmd_tile=0;
reg [6:0] k_len=64;
reg [63:0] data_in=0;
reg [3:0] result_ready=0;
wire cmd_ready,data_ready,split_valid,split_ready;
wire [1:0] owner,helper;
wire [3:0] result_valid,grant;
wire [511:0] result;
origin_auto_b36 #(G,1) dut(clk,reset,cmd_valid,cmd_tile,k_len,cmd_ready,data_valid,data_in,data_ready,result_valid,result_ready,result,grant,release_jobs,AUTO!=0,split_valid,owner,helper,split_ready);
reg [2047:0] payload;
reg [127:0] expected;
integer q,i,j,p,w,x,y,k,cycles,splits,total_splits;
task tick;begin @(posedge clk);#1;@(negedge clk);end endtask
initial begin
@(negedge clk);reset=1;tick;reset=0;total_splits=0;
for(q=0;q<80;q=q+1) begin
k=q==0?64:q==1?4:1+(q*17)%64;
cmd_tile=q%4;k_len=k;payload=0;expected=0;
for(i=0;i<4;i=i+1) for(p=0;p<k;p=p+1) payload[8*(64*i+p)+:8]=(q*31+i*23+p*17)%256;
for(i=0;i<2;i=i+1) for(j=0;j<2;j=j+1) for(p=0;p<k;p=p+1) begin
x=$signed(payload[8*(64*i+p)+:8]);y=$signed(payload[8*(128+64*j+p)+:8]);
expected[32*(2*i+j)+:32]=expected[32*(2*i+j)+:32]+x*y;
end
cmd_valid=1;#1;if(!cmd_ready) $fatal(1,"cmd");tick;cmd_valid=0;
for(w=0;w<32;w=w+1) begin data_valid=1;data_in=payload[64*w+:64];tick;end
data_valid=0;release_jobs=1;tick;release_jobs=0;
cycles=0;splits=0;
while(!result_valid[cmd_tile] && cycles<150) begin
if(split_valid && split_ready) splits=splits+1;
tick;cycles=cycles+1;
end
if(cycles>=150 || result[128*cmd_tile+:128]!==expected) $fatal(1,"matrix G=%d AUTO=%d q=%d",G,AUTO,q);
if((G==1 || !AUTO || k<=4) && splits!=0) $fatal(1,"unnecessary split");
if(q==0) begin long_cycles=cycles;if(G>=2 && AUTO && splits!=1) $fatal(1,"missing split");end
total_splits=total_splits+splits;
repeat(3) tick;
if(!result_valid[cmd_tile] || result[128*cmd_tile+:128]!==expected) $fatal(1,"hold");
result_ready=1<<cmd_tile;tick;result_ready=0;
end
$display("GRANTS=%0d AUTO=%0d 80 JOBS / RESULTS / HOLD: PASS SPLITS=%0d K64_CLOCKS=%0d",G,AUTO,total_splits,long_cycles);
done=1;
end
endmodule
module origin_auto_b36_tb;
reg clk=0;always #5 clk=~clk;
wire a,b,c;wire [31:0] ca,cb,cc;
origin_auto_case #(2,0) baseline(clk,a,ca);
origin_auto_case #(2,1) adaptive(clk,b,cb);
origin_auto_case #(1,1) limited(clk,c,cc);
initial begin wait(a&&b&&c);if(cb>=ca || cc!=ca) $fatal(1,"performance");
$display("AUTO SPEEDUP / BANDWIDTH GUARD / SHORT JOB GUARD: PASS");
$display("ALL AUTO B36 TESTS PASSED");$finish;end
initial begin #300000;$fatal(1,"timeout");end
endmodule
