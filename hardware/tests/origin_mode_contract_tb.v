// Pin-level contract: idle is data-path quiescence, NOT pending-mode commitment.
module origin_mode_contract_tb;
 reg clk=0;always #5 clk=~clk;
 reg reset=1,mode_request=0,mode_valid=0,cmd_valid=0,auto_enable=0,data_valid=0;
 reg [3:0] requested_mask=15,result_ready=0;
 reg [6:0] k_len=1;
 reg [4:0] bandwidth=16;
 reg [63:0] data_in={8{8'hfe}};
 wire mode_ready,adaptive_mode,cmd_ready,data_ready,idle,split_fire;
 wire [1:0] cmd_tile;
 wire [3:0] result_valid;
 wire [511:0] result;
 origin_top_v1 #(.PACKED_INPUT(1),.PREFETCH_INPUT(1)) dut(.*);
 task request_mode(input reg desired);
   begin
     mode_request=desired;mode_valid=1;#1;
     if(mode_ready!==1) $fatal(1,"mode handshake not ready");
     @(negedge clk);mode_valid=0;#1;
   end
 endtask
 task matrix_job;
   begin
     cmd_valid=1;#1;if(!cmd_ready)$fatal(1,"command refused");
     @(negedge clk);cmd_valid=0;data_valid=1;
     repeat(8) begin #1;if(!data_ready)$fatal(1,"data refused");@(negedge clk);end
     data_valid=0;
   end
 endtask
 initial begin #10000;$fatal(1,"mode contract timeout");end
 initial begin
   repeat(2) @(negedge clk);reset=0;
   matrix_job();request_mode(1);
   while(!result_valid[0]) @(negedge clk);
   repeat(4) begin
     #1;if(result!=={16{32'd4}} || adaptive_mode!==0 || mode_ready!==0 || idle!==0)
       $fatal(1,"held result / pending contract");
     @(negedge clk);
   end
   result_ready=1;@(negedge clk);result_ready=0;#1;
   if(idle!==1 || mode_ready!==0 || adaptive_mode!==0 || result_valid!==0)
     $fatal(1,"retirement before mode commit");
   @(negedge clk);#1;
   if(idle!==1 || mode_ready!==1 || adaptive_mode!==1) $fatal(1,"pending mode not committed");
   // Immediate empty reverse transition and reset cancellation while pending.
   @(negedge clk);request_mode(0);
   if(adaptive_mode!==0 || mode_ready!==1) $fatal(1,"idle reverse mode");
   @(negedge clk);matrix_job();request_mode(1);
   if(mode_ready!==0 || adaptive_mode!==0) $fatal(1,"expected pending before reset");
   @(negedge clk);reset=1;@(negedge clk);reset=0;#1;
   if(adaptive_mode!==0 || mode_ready!==1 || idle!==1 || result_valid!==0)
     $fatal(1,"reset failed to cancel pending transition");
   $display("REV07 MODE CONTRACT PASS pending, held-result, reverse, reset");
   $finish;
 end
endmodule
