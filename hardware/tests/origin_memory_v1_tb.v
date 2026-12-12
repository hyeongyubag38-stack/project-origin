module origin_memory_v1_tb;
reg clk=0;always #5 clk=~clk;
reg reset=1,cmd_valid=0,auto_mode=0,data_valid=0,result_ready=0;
reg [3:0] requested_mask=0;
reg [6:0] k_len=64;
reg [4:0] bandwidth=4;
reg [63:0] data_in=0;
wire cmd_ready,data_ready,result_valid,computing;
wire [511:0] result;
wire [3:0] result_mask;
wire [31:0] result_reads,result_cycles;
origin_memory_v1 dut(clk,reset,cmd_valid,auto_mode,requested_mask,k_len,bandwidth,cmd_ready,data_valid,data_in,data_ready,result_valid,result_ready,result,result_mask,result_reads,result_cycles,computing);
integer masks[0:7];
reg [511:0] expected[0:95];
integer kval[0:95],bwval[0:95],maskval[0:95];
reg [7:0] bytes[0:511];
integer q,i,j,p,w,x,y,recv=0,overlap=0,groups,reads,steps,s,d,l,rr,cc,expected_cycles;
reg [511:0] held;
reg was_stalled=0;
always @(posedge clk) if(!reset) begin
if(data_valid&&data_ready&&computing) overlap=overlap+1;
if(was_stalled && (!result_valid||result!==held)) $fatal(1,"output hold");
was_stalled=result_valid&&!result_ready;held=result;
if(result_valid&&result_ready) begin
if(result!==expected[recv]) $fatal(1,"matrix job %0d mask %0d",recv,result_mask);
if(maskval[recv]>=0&&result_mask!=maskval[recv]) $fatal(1,"mask");
reads=kval[recv]*(16-2*((result_mask&1)!=0)-2*((result_mask&2)!=0)-2*((result_mask&4)!=0)-2*((result_mask&8)!=0));
if(result_reads!=reads) $fatal(1,"reads got %0d expected %0d",result_reads,reads);
steps=kval[recv]+(result_mask==0?2:result_mask==15?6:4);
expected_cycles=0;
for(s=0;s<steps;s=s+1) begin
d=0;
for(l=0;l<4;l=l+1) for(cc=0;cc<2;cc=cc+1) begin
if(cc==0||!(result_mask&(1<<(l/2)))) begin
rr=(l>=2&&!(result_mask&(1<<(2+cc))))?2:0;
if(s>=l-rr&&s-(l-rr)<kval[recv]) d=d+1;
end
if(cc==0||!(result_mask&(1<<(2+l/2)))) begin
rr=(l>=2&&!(result_mask&(1<<cc)))?2:0;
if(s>=l-rr&&s-(l-rr)<kval[recv]) d=d+1;
end
end
expected_cycles=expected_cycles+(d==0?1:(d+bwval[recv]-1)/bwval[recv]);
end
if(result_cycles!=expected_cycles) $fatal(1,"cycles got %0d expected %0d",result_cycles,expected_cycles);
if(recv==0||recv==1||recv==2) $display("JOB %0d MASK=%0d BW=%0d READS=%0d COMPUTE=%0d",recv,result_mask,bwval[recv],result_reads,result_cycles);
recv=recv+1;
end
end
integer tick=0;
always @(negedge clk) begin tick=tick+1;result_ready=(tick%11>=4);end
initial begin
masks[0]=0;masks[1]=1;masks[2]=2;masks[3]=3;masks[4]=4;masks[5]=8;masks[6]=12;masks[7]=15;
@(negedge clk);reset=0;
for(q=0;q<96;q=q+1) begin
auto_mode=q>=72;requested_mask=masks[(q/3)%8];bandwidth=4<<(q%3);k_len=q<3?64:1+(q*17)%64;
kval[q]=k_len;bwval[q]=bandwidth;maskval[q]=auto_mode?-1:requested_mask;
expected[q]=0;
for(i=0;i<512;i=i+1) bytes[i]=$random;
for(i=0;i<4;i=i+1) for(j=0;j<4;j=j+1) for(p=0;p<k_len;p=p+1) begin
x=$signed(bytes[64*i+p]);y=$signed(bytes[256+64*j+p]);
expected[q][32*(4*i+j)+:32]=expected[q][32*(4*i+j)+:32]+x*y;
end
cmd_valid=1;#1;while(!cmd_ready) begin @(negedge clk);#1;end
@(negedge clk);cmd_valid=0;
for(w=0;w<64;w=w+1) begin
for(i=0;i<8;i=i+1) data_in[8*i+:8]=bytes[8*w+i];
data_valid=1;#1;if(!data_ready) $fatal(1,"load ready");
@(negedge clk);
end
data_valid=0;
end
while(recv<96) @(negedge clk);
if(overlap==0) $fatal(1,"no overlap");
$display("96 QUEUED MATRICES / ALL MASKS / 3 BANDWIDTHS / AUTO: PASS");
$display("READ COUNTS / COMPUTE CYCLES / OUTPUT BACKPRESSURE: PASS");
$display("OVERLAPPED INPUT CLOCKS=%0d",overlap);
$display("ALL MEMORY V1 RTL TESTS PASSED");$finish;
end
initial begin #2000000;$fatal(1,"timeout");end
endmodule
