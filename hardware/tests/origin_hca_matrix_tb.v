module origin_hca_matrix_tb;
 reg clk=0;always #5 clk=~clk;
 reg reset=1,start=0;
 reg [6:0] k;
 reg [2047:0] a,b;
 wire ready,done;
 wire [511:0] result;
 origin_hca_matrix dut(clk,reset,start,k,a,b,ready,done,result);
 integer n,i,j,l,refsum,seed=42,cycles;
 initial begin
 repeat(2) @(negedge clk);reset=0;
 for(n=0;n<64;n=n+1) begin
 k=n+1;
 for(i=0;i<256;i=i+1) begin a[i*8+:8]=$random(seed);b[i*8+:8]=$random(seed);end
 if(n%8==0) begin a={256{8'h80}};b={256{8'h80}};end
 start=1;@(negedge clk);start=0;cycles=0;
 while(!done) begin @(negedge clk);cycles=cycles+1;if(cycles>10000) $fatal(1,"timeout");end
 for(i=0;i<4;i=i+1) for(j=0;j<4;j=j+1) begin
 refsum=0;
 for(l=0;l<k;l=l+1) refsum=refsum+$signed(a[(i*64+l)*8+:8])*$signed(b[(l*4+j)*8+:8]);
 if(result[(i*4+j)*32+:32]!==refsum) $fatal(1,"matrix mismatch K=%0d row=%0d col=%0d",k,i,j);
 end
 end
 $display("HCA MATRIX PASS 64 matrices all K=1..64");$finish;
 end
endmodule
