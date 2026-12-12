module origin_adaptive_b34_tb;
reg clk=0;always #5 clk=~clk;
reg reset=0;
reg [3:0] links=0,tile_clear=0,tile_enable=0;
reg [63:0] a_in=0,b_in=0;
reg [7:0] a_valid=0,b_valid=0;
wire config_valid,control_valid;
wire [511:0] result;
origin_adaptive_b34 dut(clk,reset,links,tile_clear,tile_enable,a_in,b_in,a_valid,b_valid,config_valid,control_valid,result);
integer m,q,i,j,t,k,p,h,w,rr,cc,ai,bi;
integer aa[0:7][0:15],bb[0:7][0:15];
integer expected[0:15];
reg [511:0] saved;
task tick;begin @(posedge clk);#1;@(negedge clk);end endtask
task check;begin
for(p=0;p<16;p=p+1) if($signed(result[32*p+:32])!==expected[p]) $fatal(1,"mask=%d PE=%d got=%d expected=%d",links,p,$signed(result[32*p+:32]),expected[p]);
end endtask
initial begin
@(negedge clk);
for(m=0;m<16;m=m+1) begin
links=m;#1;
if(config_valid !== (m==0||m==1||m==2||m==3||m==4||m==8||m==12||m==15)) $fatal(1,"mask");
if(config_valid) for(q=0;q<100;q=q+1) begin
k=1+($urandom%16);
reset=1;tile_enable=0;tick;reset=0;
for(i=0;i<8;i=i+1) for(j=0;j<k;j=j+1) begin aa[i][j]=$signed($urandom%256)-128;bb[i][j]=$signed($urandom%256)-128;end
for(i=0;i<4;i=i+1) for(j=0;j<4;j=j+1) begin
ai=2*i+((links[i/2])?0:j/2);
bi=2*j+((links[2+j/2])?0:i/2);
expected[4*i+j]=0;
for(t=0;t<k;t=t+1) expected[4*i+j]=expected[4*i+j]+aa[ai][t]*bb[bi][t];
end
tile_enable=15;
for(t=0;t<k+6;t=t+1) begin
a_valid=0;b_valid=0;a_in=0;b_in=0;
for(i=0;i<8;i=i+1) begin
rr=i/2;cc=i%2;
h=links[2+cc];w=links[cc];
p=t-(h?rr:rr%2);
if(p>=0&&p<k) begin a_in[8*i+:8]=aa[i][p];a_valid[i]=1;end
p=t-(w?rr:rr%2);
if(p>=0&&p<k) begin b_in[8*i+:8]=bb[i][p];b_valid[i]=1;end
end
if(t%3==0) begin tile_enable=0;tick;tile_enable=15;end
tick;
end
check;
end
end
$display("800 RANDOM CASES / 8 PARTITIONS / GLOBAL STALL: PASS");
links=0;reset=1;tile_enable=0;tick;reset=0;
a_in={8{8'd2}};b_in={8{8'd3}};a_valid=255;b_valid=255;tile_enable=15;
repeat(5) tick;
saved=result;
tile_clear=1;tile_enable=14;tick;tile_clear=0;
for(i=0;i<4;i=i+1) for(j=0;j<4;j=j+1) begin
p=4*i+j;
if(i<2&&j<2) begin if(result[32*p+:32]!==0) $fatal(1,"local clear");end
else if(result[32*p+:32]!==saved[32*p+:32]+6) $fatal(1,"other tile interrupted");
end
tile_enable=1; saved=result;repeat(5) tick;
for(i=0;i<4;i=i+1) for(j=0;j<4;j=j+1) begin
p=4*i+j;
if(i<2&&j<2) begin if(result[32*p+:32]==0) $fatal(1,"reuse");end
else if(result[32*p+:32]!==saved[32*p+:32]) $fatal(1,"local hold");
end
links=1;tile_enable=1;#1;if(control_valid!==0) $fatal(1,"linked control");
saved=result;tick;if(result!==saved) $fatal(1,"invalid control hold");
links=5;tile_enable=15;#1;if(config_valid!==0) $fatal(1,"invalid links");
tick;if(result!==saved) $fatal(1,"invalid mask hold");
$display("LOCAL CLEAR / REUSE / HOLD / INVALID CONTROL: PASS");
$display("ALL ADAPTIVE B34 RTL TESTS PASSED");$finish;
end
endmodule
