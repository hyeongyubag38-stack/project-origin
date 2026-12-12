module origin_scheduler_v1_tb;
reg clk=0;always #5 clk=~clk;
reg reset=1,cmd_valid=0,data_valid=0,auto_enable=1;
reg [6:0] k_len=64;
reg [4:0] bandwidth=8;
reg [63:0] data_in=0;
reg [3:0] result_ready=0;
wire cmd_ready,data_ready,idle,split_valid,split_ready;
wire [1:0] cmd_tile,owner,helper;
wire [3:0] result_valid,grant;
wire [511:0] result;
origin_scheduler_v1 dut(clk,reset,cmd_valid,k_len,cmd_ready,bandwidth,cmd_tile,idle,data_valid,data_in,data_ready,result_valid,result_ready,result,grant,auto_enable,split_valid,owner,helper,split_ready);
reg [127:0] expected[0:3];
reg [3:0] pending=0,held_valid=0;
reg [511:0] held;
reg [7:0] bytes[0:255];
integer q,i,j,p,w,x,y,slot,received=0,splits=0,clocks=0,lim,phase;
integer baseline,adaptive;
always @(posedge clk) if(!reset) begin
clocks=clocks+1;
lim=bandwidth/4;
if($countones(grant)>lim) $fatal(1,"bandwidth");
if(split_valid&&split_ready) begin
if(bandwidth==4||!auto_enable) $fatal(1,"split guard");
splits=splits+1;
end
for(integer z=0;z<4;z=z+1) begin
if(held_valid[z]&&(!result_valid[z]||result[128*z+:128]!==held[128*z+:128])) $fatal(1,"hold");
if(result_valid[z]&&result_ready[z]) begin
if(!pending[z]||result[128*z+:128]!==expected[z]) $fatal(1,"result tile %0d",z);
pending[z]=0;received=received+1;
end
end
held_valid=result_valid&~result_ready;held=result;
end
task send;
input integer length;
begin
k_len=length;
for(i=0;i<256;i=i+1) bytes[i]=$random;
cmd_valid=1;#1;while(!cmd_ready) begin @(negedge clk);#1;end
slot=cmd_tile;
if(pending[slot]) $fatal(1,"allocation");
expected[slot]=0;pending[slot]=1;
for(i=0;i<2;i=i+1) for(j=0;j<2;j=j+1) for(p=0;p<length;p=p+1) begin
x=$signed(bytes[64*i+p]);y=$signed(bytes[128+64*j+p]);
expected[slot][32*(2*i+j)+:32]=expected[slot][32*(2*i+j)+:32]+x*y;
end
@(negedge clk);cmd_valid=0;
for(w=0;w<32;w=w+1) begin
for(i=0;i<8;i=i+1) data_in[8*i+:8]=bytes[8*w+i];
data_valid=1;@(negedge clk);
end
data_valid=0;
end
endtask
integer tick=0;
always @(negedge clk) begin tick=tick+1;result_ready=tick%9<5?15:0;end
initial begin
@(negedge clk);reset=0;
for(phase=0;phase<3;phase=phase+1) begin
bandwidth=4<<phase;
for(q=0;q<40;q=q+1) send(1+(q*17)%64);
while(!idle) @(negedge clk);
end
if(received!=120) $fatal(1,"count");
$display("120 AUTO ALLOCATED JOBS / 3 BANDWIDTHS / BACKPRESSURE: PASS");
bandwidth=8;auto_enable=0;send(64);baseline=clocks;while(!idle) @(negedge clk);baseline=clocks-baseline;
auto_enable=1;send(64);adaptive=clocks;while(!idle) @(negedge clk);adaptive=clocks-adaptive;
if(splits==0||adaptive>=baseline) $fatal(1,"split improvement");
$display("K64 BASELINE=%0d ADAPTIVE=%0d SPLITS=%0d",baseline,adaptive,splits);
$display("ALL SCHEDULER V1 RTL TESTS PASSED");$finish;
end
initial begin #2000000;$fatal(1,"timeout");end
endmodule
