module origin_top_v1_tb;
reg clk=0;always #5 clk=~clk;
reg reset=1,mode_request=0,mode_valid=0,cmd_valid=0,auto_enable=1,data_valid=0;
reg [3:0] requested_mask=0,result_ready=0;
reg [6:0] k_len=64;
reg [4:0] bandwidth=8;
reg [63:0] data_in=0;
wire mode_ready,adaptive_mode,cmd_ready,data_ready,idle,split_fire;
wire [1:0] cmd_tile;
wire [3:0] result_valid;
wire [511:0] result;
origin_top_v1 dut(clk,reset,mode_request,mode_valid,mode_ready,adaptive_mode,cmd_valid,auto_enable,requested_mask,k_len,bandwidth,cmd_ready,cmd_tile,data_valid,data_in,data_ready,result_valid,result_ready,result,idle,split_fire);
integer phase,q,i,j,p,w,x,y,n,slot,splits=0,received=0;
reg [7:0] bytes[0:511];
reg [511:0] expected;
always @(posedge clk) if(!reset&&split_fire) splits=splits+1;
task job;
input integer dim;
begin
n=dim*128;
expected=0;
for(i=0;i<n;i=i+1) bytes[i]=$random;
for(i=0;i<dim;i=i+1) for(j=0;j<dim;j=j+1) for(p=0;p<k_len;p=p+1) begin
x=$signed(bytes[64*i+p]);y=$signed(bytes[64*dim+64*j+p]);
expected[32*(dim*i+j)+:32]=expected[32*(dim*i+j)+:32]+x*y;
end
cmd_valid=1;#1;while(!cmd_ready) begin @(negedge clk);#1;end
slot=adaptive_mode?cmd_tile:0;
@(negedge clk);cmd_valid=0;
for(w=0;w<n/8;w=w+1) begin
for(i=0;i<8;i=i+1) data_in[8*i+:8]=bytes[8*w+i];
data_valid=1;#1;if(!data_ready) $fatal(1,"data ready");
@(negedge clk);
end
data_valid=0;
mode_request=!adaptive_mode;mode_valid=1;
while(!result_valid[slot]) begin #1;if(mode_ready) $fatal(1,"unsafe mode switch");@(negedge clk);end
repeat(4) begin
#1;if(mode_ready||!result_valid[slot]) $fatal(1,"held result");
if(dim==4 && result!==expected) $fatal(1,"matrix mismatch");
if(dim==2 && result[128*slot+:128]!==expected[127:0]) $fatal(1,"adaptive mismatch");
@(negedge clk);
end
mode_valid=0;result_ready=1<<slot;@(negedge clk);result_ready=0;
while(!idle) @(negedge clk);
received=received+1;
end
endtask
initial begin
@(negedge clk);reset=0;
for(phase=0;phase<12;phase=phase+1) begin
mode_request=phase%2;mode_valid=1;#1;if(!mode_ready) $fatal(1,"mode ready");
@(negedge clk);mode_valid=0;#1;if(adaptive_mode!==mode_request) $fatal(1,"mode change");
@(negedge clk);
bandwidth=4<<((phase/2)%3);
for(q=0;q<8;q=q+1) begin
k_len=q==0?64:1+(q*13+phase)%64;
job(adaptive_mode?2:4);
end
end
if(received!=96||splits==0) $fatal(1,"coverage");
$display("96 MATRICES / 12 MODE PHASES / 3 BANDWIDTHS: PASS");
$display("MODE SWITCH GUARD / OUTPUT HOLD: PASS");
$display("AUTO SPLITS=%0d",splits);
$display("ALL TOP V1 RTL TESTS PASSED");$finish;
end
initial begin #2000000;$fatal(1,"timeout");end
endmodule
