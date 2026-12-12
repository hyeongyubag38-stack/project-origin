module origin_stress_case #(parameter G=2)(input wire clk,output reg done=0);
reg reset=0,cmd_valid=0,data_valid=0,release_jobs=0;
reg [1:0] cmd_tile=0;
reg [6:0] k_len=64;
reg [63:0] data_in=0;
wire cmd_ready,data_ready;
wire [3:0] result_valid,grant;
wire [511:0] result;
origin_multi_b35 #(G,1) dut(clk,reset,cmd_valid,cmd_tile,k_len,cmd_ready,data_valid,data_in,data_ready,result_valid,4'b0,result,grant,release_jobs);
reg [2047:0] payload[0:3];
reg [127:0] expected[0:3];
integer i,j,p,q,w,x,y,cycles,contended,count,requests;
integer served[0:3],waits[0:3];
reg [511:0] saved;
task tick;begin @(posedge clk);#1;@(negedge clk);end endtask
initial begin
for(q=0;q<4;q=q+1) begin
payload[q]=0;expected[q]=0;served[q]=0;waits[q]=0;
for(i=0;i<4;i=i+1) for(p=0;p<64;p=p+1)
payload[q][8*(64*i+p)+:8]=(q*37+i*19+p*13)%256;
for(i=0;i<2;i=i+1) for(j=0;j<2;j=j+1) for(p=0;p<64;p=p+1) begin
x=$signed(payload[q][8*(64*i+p)+:8]);y=$signed(payload[q][8*(128+64*j+p)+:8]);
expected[q][32*(2*i+j)+:32]=expected[q][32*(2*i+j)+:32]+x*y;
end
end
@(negedge clk);reset=1;tick;reset=0;
for(q=0;q<4;q=q+1) begin
cmd_tile=q;cmd_valid=1;#1;if(!cmd_ready) $fatal(1,"cmd");tick;cmd_valid=0;
for(w=0;w<32;w=w+1) begin data_valid=1;data_in=payload[q][64*w+:64];#1;if(!data_ready) $fatal(1,"data");tick;end
data_valid=0;
end
if(grant!=0 || result_valid!=0) $fatal(1,"early launch");
release_jobs=1;tick;release_jobs=0;tick;
cycles=0;contended=0;
while(result_valid!=15 && cycles<300) begin
count=0;requests=0;
for(i=0;i<4;i=i+1) begin
if(dut.state[i]==3) begin
requests=requests+1;
if(grant[i]) begin served[i]=served[i]+1;waits[i]=0;end
else begin waits[i]=waits[i]+1;if(waits[i]>=4/G) $fatal(1,"starvation G=%d",G);end
end
if(grant[i]) count=count+1;
end
if(count!=(requests>G?G:requests)) $fatal(1,"grant count");
if(requests>G) contended=contended+1;
cycles=cycles+1;tick;
end
if(cycles!=264/G || result_valid!=15) $fatal(1,"cycle count G=%d cycles=%d",G,cycles);
for(i=0;i<4;i=i+1) if(served[i]!=66 || result[128*i+:128]!==expected[i]) $fatal(1,"result or service G=%d tile=%d",G,i);
if(G<4 && contended==0) $fatal(1,"no contention");
saved=result;repeat(5) tick;if(result!==saved || result_valid!=15) $fatal(1,"hold");
$display("BW=%0d B/CLK COMPUTE=%0d CONTENTION=%0d ALL FOUR RESULTS / FAIRNESS / HOLD: PASS",4*G,cycles,contended);
done=1;
end
endmodule
module origin_stress_b35_tb;
reg clk=0;always #5 clk=~clk;
wire a,b,c;
origin_stress_case #(1) x(clk,a);
origin_stress_case #(2) y(clk,b);
origin_stress_case #(4) z(clk,c);
initial begin wait(a&&b&&c);$display("ALL MEMORY STRESS TESTS PASSED");$finish;end
initial begin #100000;$fatal(1,"timeout");end
endmodule
