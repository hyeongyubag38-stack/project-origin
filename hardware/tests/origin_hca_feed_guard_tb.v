// Independent D64 matrix feeder performance and nonaccepted lane regression.
module origin_hca_feed_guard_tb;
 reg clk=0; always #5 clk=~clk;
 reg reset=1,start=0;
 reg [6:0] k=1;
 reg [2047:0] a=0,b=0;
 wire ready,done;
 wire [511:0] result;
 origin_hca_matrix #(.DEPTH(64)) dut(clk,reset,start,k,a,b,ready,done,result);
 reg [11:0] held=0;
 reg [383:0] prior=0;
 integer lane;
 always @(posedge clk) begin
   if(reset) begin held<=0;prior<=0;end
   else begin
     for(lane=0;lane<12;lane=lane+1)
       if(held[lane] && (dut.pending[lane]!==1'b1 || dut.tasks[32*lane+:32]!==prior[32*lane+:32]))
         $fatal(1,"HCA held lane changed lane=%0d",lane);
     held<=dut.pending & ~dut.accept;
     prior<=dut.tasks;
   end
 end
 integer total=0, job;
 task run_job(input integer len,input integer seed);
   integer i,j,l,sum,empty_cycles,clocks,accepted;
   reg signed [7:0] x,y;
   reg [511:0] oracle;
   begin
     k=len; a=0;b=0;oracle=0;
     for(i=0;i<4;i=i+1)
       for(l=0;l<len;l=l+1) begin
         a[(i*64+l)*8+:8]=(seed*13+i*23+l*11)%256-128;
         b[(l*4+i)*8+:8]=(seed*17+i*37+l*19)%256-128;
       end
     for(i=0;i<4;i=i+1) for(j=0;j<4;j=j+1) begin
       sum=0;
       for(l=0;l<len;l=l+1) begin
         x=a[(i*64+l)*8+:8]; y=b[(l*4+j)*8+:8]; sum=sum+x*y;
       end
       oracle[(4*i+j)*32+:32]=sum;
     end
     start=1; #1; if(ready!==1) $fatal(1,"HCA start rejected");
     @(negedge clk); start=0; clocks=1; empty_cycles=0; accepted=0;
     a='1;b=0;k=0; // accepted operands must be latched
     while(done!==1) begin
       if(ready!==0 || clocks>2000) $fatal(1,"HCA premature ready/timeout");
       if(dut.state==2 && dut.pending==0 && dut.cursor<16*len) empty_cycles=empty_cycles+1;
       for(j=0;j<12;j=j+1) if(dut.pending[j]&&dut.accept[j]) accepted=accepted+1;
       @(negedge clk); clocks=clocks+1;
     end
     if(result!==oracle || accepted!=16*len || ready!==1) $fatal(1,"HCA arithmetic/acceptance");
     if(empty_cycles!=1) $fatal(1,"HCA feed setup regression K=%0d empty=%0d",len,empty_cycles);
     if(len==64) total=total+clocks;
   end
 endtask
 initial begin
   repeat(2) @(negedge clk);reset=0;
   run_job(1,1);run_job(13,2);
   for(job=0;job<24;job=job+1) run_job(64,job+3);
   if(total>2616) $fatal(1,"HCA dense cycle regression: %0d > 2616",total);
   $display("HCA FEED GUARD PASS jobs=26 dense_jobs=24 dense_cycles=%0d",total);
   $finish;
 end
endmodule
