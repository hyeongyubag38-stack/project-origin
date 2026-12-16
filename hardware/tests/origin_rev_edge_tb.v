module origin_rev_edge_tb;
 reg clk=0;always #5 clk=~clk;
 reg reset=1,clear=0,issue=0;reg [9:0] tv=0;reg [319:0] tasks=0;reg [159:0] products=0;
 wire [511:0] result;wire busy;
 origin_hyb_reduce dut(clk,reset,clear,issue,tv,tasks,products,result,busy);
 reg hc=0;reg [11:0] iv=0;reg [383:0] id=0;
 wire [11:0] r0,r1;wire [511:0] s0,s1;wire idle0,idle1;
 origin_hca_system #(.DEPTH(16)) h0(clk,reset,1'b1,hc,iv,id,r0,s0,idle0);
 origin_hca_system_opt #(.DEPTH(16)) h1(clk,reset,1'b1,hc,iv,id,r1,s1,idle1);
 integer i,t;
 task drain_reduce;begin issue=0;repeat(4) @(negedge clk);if(busy) $fatal(1,"busy");end endtask
 initial begin
 repeat(2) @(negedge clk);reset=0;
 issue=1;tv='1;products={10{16'h7fff}};@(negedge clk);drain_reduce;
 if($signed(result[31:0])!=327670) $fatal(1,"positive overflow");
 issue=1;products={10{16'h8000}};@(negedge clk);drain_reduce;
 if($signed(result[31:0])!=-10) $fatal(1,"negative overflow");
 clear=1;@(negedge clk);clear=0;if(result!==0) $fatal(1,"reduce clear");
 for(i=0;i<12;i=i+1) id[i*32+:32]=32'h00000203;
 iv='1;#1;if(r0!==12'hfff||r1!==12'hfff) $fatal(1,"initial acceptance");
 @(negedge clk);iv=0;hc=1;#1;if(idle0||idle1||r0||r1) $fatal(1,"clear barrier");
 @(negedge clk);hc=0;
 for(t=0;t<100&&!(idle0&&idle1);t=t+1) @(negedge clk);
 if(!(idle0&&idle1)||s0!==0||s1!==0) $fatal(1,"lost clear");
 iv=1;@(negedge clk);iv=0;
 for(t=0;t<100&&!(idle0&&idle1);t=t+1) @(negedge clk);
 if(!(idle0&&idle1)||s0!==512'd6||s1!==512'd6) $fatal(1,"post clear");
 $display("REV EDGE PASS signed extrema and busy clear both engines");$finish;
 end
endmodule
