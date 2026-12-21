module origin_topology_v1_tb;
reg clk=0;always #5 clk=~clk;
reg reset=1,request_valid=0,auto_mode=0;
reg [3:0] requested_mask=0,tile_busy=0;
reg [6:0] k_len=64;
reg [4:0] bandwidth=8;
wire request_ready,changed,error;
wire [3:0] links;
origin_topology_v1 dut(clk,reset,request_valid,auto_mode,requested_mask,k_len,bandwidth,tile_busy,request_ready,links,changed,error);
integer m,k,b,c,s,l,rows,cols,d,cost,best,expected,previous,invalid_count;
task submit;
begin request_valid=1;@(posedge clk);#1;@(negedge clk);request_valid=0;end
endtask
initial begin
@(negedge clk);reset=0;
for(m=0;m<16;m=m+1) begin
previous=links;requested_mask=m;submit;
if(m==0||m==1||m==2||m==3||m==4||m==8||m==12||m==15) begin
if(error||links!=m||changed!=(previous!=m)) $fatal(1,"manual mask");
end else if(!error||links!=previous||changed) $fatal(1,"invalid mask");
end
$display("8 VALID / 8 INVALID MASKS: PASS");
auto_mode=1;
for(k=1;k<=64;k=k+1) for(b=1;b<=16;b=b+1) begin
k_len=k;bandwidth=b;best=100000;expected=15;
for(c=0;c<3;c=c+1) begin
rows=c==0?4:2;cols=c==2?2:4;cost=1;
for(s=0;s<k+rows+cols-2;s=s+1) begin
d=0;
for(l=0;l<rows;l=l+1) if(s>=l&&s<k+l) d=d+1;
for(l=0;l<cols;l=l+1) if(s>=l&&s<k+l) d=d+1;
d=d*(1<<c);cost=cost+(d==0?1:(d+b-1)/b);
end
if(cost<best) begin best=cost;expected=c==0?15:c==1?3:0;end
end
previous=links;submit;if(error||links!=expected||changed!=(previous!=expected)) $fatal(1,"auto K=%0d BW=%0d",k,b);
end
$display("1024 AUTO COST CASES: PASS");
k_len=64;bandwidth=4;submit;if(links!=15) $fatal(1,"low BW");
bandwidth=16;submit;if(links!=0) $fatal(1,"high BW");
auto_mode=0;requested_mask=15;tile_busy=4'b0100;request_valid=1;
repeat(5) begin @(posedge clk);#1;if(request_ready||links!=0||changed||error) $fatal(1,"busy hold");@(negedge clk);end
tile_busy=0;submit;if(links!=15||!changed) $fatal(1,"release");
auto_mode=1;k_len=0;submit;if(!error||links!=15) $fatal(1,"invalid K");
k_len=64;bandwidth=0;submit;if(!error||links!=15) $fatal(1,"invalid BW");
// All out-of-domain encoded K/BW pairs must reject without state change.
invalid_count=0;
for(k=0;k<128;k=k+1) for(b=0;b<32;b=b+1) begin
 if(k==0||k>64||b==0||b>16) begin
  previous=links;k_len=k;bandwidth=b;submit;
  if(!error||changed||links!=previous) $fatal(1,"invalid auto K=%0d BW=%0d",k,b);
  invalid_count=invalid_count+1;
 end
end
if(invalid_count!=3072) $fatal(1,"invalid count");
$display("REV04 INVALID AUTO CASES: %0d PASS",invalid_count);
// Manual mode ignores K/BW as before; no auto-domain gate on manual.
auto_mode=0;k_len=0;bandwidth=0;requested_mask=3;previous=links;submit;
if(error||links!=3||changed!=(previous!=3)) $fatal(1,"manual bypass");
// Reset blocks acceptance and clears links/pulses even with valid request.
reset=1;request_valid=1;requested_mask=15;
@(posedge clk);#1;if(request_ready||links!=0||changed||error) $fatal(1,"reset gate");
@(negedge clk);reset=0;request_valid=0;
requested_mask=12;submit;if(error||links!=12||!changed) $fatal(1,"reset recovery");
@(posedge clk);#1;if(error||changed) $fatal(1,"pulse");
$display("BUSY HOLD / RELEASE / INVALID INPUT / PULSE: PASS");
$display("ALL TOPOLOGY V1 RTL TESTS PASSED");$finish;
end
endmodule
