module origin_hca_system_opt_tb;
 parameter D=16;
 reg clk=0;always #5 clk=~clk;
 reg reset=1,clear=0;
 reg [11:0] iv=0;
 reg [383:0] data=0;
 wire [11:0] ready;
 wire [511:0] sums;
 wire idle;
 origin_hca_system_opt #(.DEPTH(D)) dut(clk,reset,1'b1,clear,iv,data,ready,sums,idle);
 integer refsum[0:15];
 integer i,j,k,n,seed=42,accepted=0,cycles=0;
 reg signed [7:0] a,b;
 reg [11:0] fire;
 initial begin
 repeat(2) @(negedge clk);reset=0;
 for(n=0;n<20;n=n+1) begin
 for(i=0;i<16;i=i+1) refsum[i]=0;
 clear=1;@(negedge clk);clear=0;
 for(k=0;k<64;k=k+1) begin
 for(j=0;j<16;j=j+1) begin
 a=(n%2==0)?-128:$random(seed);b=$random(seed);
 data[(j%12)*32+:32]={12'b0,j[3:0],a,b};iv[j%12]=1;
 refsum[j]=refsum[j]+a*b;
 if(j%12==11 || j==15) begin
 while(|iv) begin
 #1;fire=iv&ready;@(posedge clk);#1;iv=iv&~fire;@(negedge clk);cycles=cycles+1;
 if(cycles>100000) $fatal(1,"timeout");
 end
 end
 end
 end
 while(!idle) begin @(negedge clk);cycles=cycles+1;if(cycles>100000) $fatal(1,"timeout");end
 for(i=0;i<16;i=i+1) if(sums[i*32+:32]!==refsum[i]) $fatal(1,"destination mismatch %0d",i);
 end
 $display("HCA SYSTEM DEPTH=%0d PASS jobs=20 products=20480 cycles=%0d",D,cycles);$finish;
 end
endmodule
