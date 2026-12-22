module origin_mem16_candidate_tb #(parameter XOR_LAYOUT=1);
 reg clk=0;always #5 clk=~clk;
 reg reset=1;
 reg [7:0] wr_valid=0;
 reg [79:0] wr_addr=0;
 reg [63:0] wr_data=0;
 wire [7:0] wr_ready;
 reg [15:0] rd_valid=0,rsp_ready=16'hffff;
 reg [159:0] rd_addr=0;
 wire [15:0] rd_ready,rsp_valid,rsp_error;
 wire [127:0] rsp_data;
 origin_mem16_candidate #(.XOR_LAYOUT(XOR_LAYOUT)) dut(.*);
 reg [7:0] golden[0:1023];
 integer writes=0,reads=0,ticks=0;
 reg [15:0] responses=0;
 reg [127:0] expected=0;
 integer i;
 // Scoreboard models accepted operations, not bank mapping; read and write at the
 // same logical address must never be accepted together. Held responses stay stable.
 always @(posedge clk) begin
   if(reset) begin responses=0;expected=0;end
   else begin
     ticks=ticks+1;
     if(rsp_valid!==responses || rsp_error!==0) $fatal(1,"response validity");
     for(i=0;i<16;i=i+1) if(responses[i] && rsp_data[8*i+:8]!==expected[8*i+:8])
       $fatal(1,"response byte mismatch lane=%0d",i);
     for(i=0;i<8;i=i+1) if(wr_valid[i]&&wr_ready[i]) begin
       for(integer j=0;j<16;j=j+1)
         if(rd_valid[j]&&rd_ready[j]&&wr_addr[10*i+:10]==rd_addr[10*j+:10]) $fatal(1,"read/write collision accepted");
       golden[wr_addr[10*i+:10]]=wr_data[8*i+:8];writes=writes+1;
     end
     for(i=0;i<16;i=i+1) begin
       if(rsp_ready[i]) responses[i]=0;
       if(rd_valid[i]&&rd_ready[i]) begin
         if(responses[i]) $fatal(1,"overwrote held response");
         expected[8*i+:8]=golden[rd_addr[10*i+:10]];responses[i]=1;reads=reads+1;
       end
     end
   end
 end
 task drain_writes;
   reg [7:0] accepted;
   begin
     while(wr_valid) begin
       #1;accepted=wr_ready&wr_valid;
       @(negedge clk);wr_valid=wr_valid&~accepted;
     end
   end
 endtask
 task drain_reads;
   reg [15:0] accepted;
   begin
     while(rd_valid) begin
       #1;accepted=rd_ready&rd_valid;
       @(negedge clk);rd_valid=rd_valid&~accepted;
     end
     @(negedge clk);
   end
 endtask
 integer base,l,n,start_reads,tries;
 initial begin #1000000;$fatal(1,"memory progress timeout");end
 initial begin
   repeat(2) @(negedge clk);reset=0;
   // All 1024 addresses, including groups mapping to the same bank.
   for(base=0;base<1024;base=base+8) begin
     wr_valid=8'hff;
     for(l=0;l<8;l=l+1) begin wr_addr[10*l+:10]=base+l;wr_data[8*l+:8]=((base+l)*29)^( (base+l)>>4);end
     drain_writes();
   end
   for(base=0;base<1024;base=base+16) begin
     rd_valid=16'hffff;
     for(l=0;l<16;l=l+1) rd_addr[10*l+:10]=base+l;
     drain_reads();
   end
   if(writes!=1024 || reads!=1024) $fatal(1,"address coverage incomplete");
   // Coalescing and held read response; a new request in the same bank must wait.
   rsp_ready=16'hfffe;rd_valid=3;rd_addr[9:0]=10'd42;rd_addr[19:10]=10'd42;
   #1;if(rd_ready[1:0]!==2'b11)$fatal(1,"coalescing");
   @(negedge clk);rd_valid=2;rd_addr[19:10]=10'd42;
   repeat(5) begin #1;if(rd_ready[1])$fatal(1,"blocked bank accepted");@(negedge clk);end
   rsp_ready=16'hffff;drain_reads();
   // A stable read survives continuous same-address writes. The cycle that
   // grants the read must not grant the conflicting write.
   rd_valid=1;rd_addr[9:0]=10'd100;wr_valid=1;wr_addr[9:0]=10'd100;
   wr_data[7:0]=8'h91;tries=0;start_reads=reads;
   while(reads==start_reads) begin
     #1;if(tries>=9)$fatal(1,"bounded read delay violated");
     @(negedge clk);tries=tries+1;
   end
   rd_valid=0;drain_writes();@(negedge clk);
   // Re-read the latest committed value.
   rd_valid=1;rd_addr[9:0]=10'd100;drain_reads();
   // Reset discards pending response without erasing memory.
   rsp_ready=0;rd_valid=1;rd_addr[9:0]=10'd55;
   #1;if(!rd_ready[0])$fatal(1,"reset test launch");
   @(negedge clk);rd_valid=0;reset=1;@(negedge clk);reset=0;rsp_ready=16'hffff;
   rd_valid=1;rd_addr[9:0]=10'd55;drain_reads();
   $display("MEM16 CANDIDATE PASS XOR=%0d writes=%0d reads=%0d conflict_wait=%0d ticks=%0d",XOR_LAYOUT,writes,reads,tries,ticks);
   $finish;
 end
endmodule
