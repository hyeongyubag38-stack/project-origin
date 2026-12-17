module origin_hca_matrix_tb;
 reg clk=0;always #5 clk=~clk;
 reg reset=1,start=0;
 reg [6:0] k;
 reg [2047:0] a,b;
 wire ready,done;
 wire [511:0] result;
 origin_hca_matrix dut(clk,reset,start,k,a,b,ready,done,result);
 integer n,i,j,l,refsum,seed=42,cycles;
 // REV02: test the external start/ready contract, not just arithmetic.
 task reject_length(input [6:0] bad_k);
 begin
 k=bad_k;start=1;#1;
 if(ready!==1'b0) $fatal(1,"invalid K accepted: %0d",bad_k);
 @(negedge clk);
 if(done!==1'b0 || ready!==1'b0) $fatal(1,"invalid command changed handshake");
 start=0;#1;
 if(ready!==1'b1) $fatal(1,"invalid command left idle");
 end
 endtask
 initial begin
 k=1;a=0;b=0;start=1;
 repeat(2) begin @(negedge clk);if(ready!==1'b0 || done!==1'b0) $fatal(1,"reset handshake");end
 start=0;reset=0;#1;
 if(ready!==1'b1) $fatal(1,"idle not ready");
 reject_length(0);
 for(n=65;n<128;n=n+1) reject_length(n);
 // Launch a valid job, then reset during FEED. No stale result may complete.
 @(negedge clk);k=64;a={256{8'h01}};b={256{8'h02}};start=1;#1;
 if(ready!==1'b1) $fatal(1,"valid K64 not ready");
 @(negedge clk);#1;
 if(ready!==1'b0) $fatal(1,"busy accepted a second command");
 start=0;
 repeat(4) @(negedge clk);
 reset=1;start=1;#1;
 if(ready!==1'b0) $fatal(1,"ready asserted during busy reset");
 @(negedge clk);start=0;reset=0;#1;
 if(ready!==1'b1 || done!==1'b0) $fatal(1,"reset recovery");
 repeat(8) begin @(negedge clk);if(done!==1'b0 || ready!==1'b1) $fatal(1,"stale job after reset");end
 $display("REV02 COMMAND PASS all invalid K, reset, busy, abort/recovery");

 for(n=0;n<64;n=n+1) begin
 k=n+1;
 for(i=0;i<256;i=i+1) begin a[i*8+:8]=$random(seed);b[i*8+:8]=$random(seed);end
 if(n%8==0) begin a={256{8'h80}};b={256{8'h80}};end
 start=1;#1;if(ready!==1'b1) $fatal(1,"valid K rejected: %0d",k);
 @(negedge clk);#1;if(ready!==1'b0) $fatal(1,"busy ready K=%0d",k);
 start=0;cycles=0;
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
