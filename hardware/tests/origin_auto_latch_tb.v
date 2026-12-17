`timescale 1ns/1ps
module origin_auto_latch_tb;
reg clk=0; always #5 clk=~clk;
reg reset=1,mode_request=0,mode_valid=0,cmd_valid=0,auto_enable=0,data_valid=0;
reg [3:0] requested_mask=0,result_ready=15;
reg [6:0] k_len=64;
reg [4:0] bandwidth=16;
reg [63:0] data_in=0;
wire mode_ready,adaptive_mode,cmd_ready,data_ready,idle,split_fire;
wire [1:0] cmd_tile;
wire [3:0] result_valid;
wire [511:0] result;
origin_top_v1 dut(clk,reset,mode_request,mode_valid,mode_ready,adaptive_mode,cmd_valid,auto_enable,requested_mask,k_len,bandwidth,cmd_ready,cmd_tile,data_valid,data_in,data_ready,result_valid,result_ready,result,idle,split_fire);
reg [3:0] live=0,allowed=0;
integer expected[0:3][0:3];
integer per_split[0:3];
integer received=0,total_splits=0,mixed_splits=0;
integer m,l;
function integer operand(input integer tag,input integer side,input integer vec,input integer p);
begin operand=((tag*3+side*5+vec*2+p*(side+1))%15)-7;end
endfunction
always @(posedge clk) if(!reset) begin
 if(split_fire) begin
  if(!live[dut.owner] || !allowed[dut.owner]) $fatal(1,"split for disabled or unaccepted owner %0d",dut.owner);
  if(live[dut.helper]) $fatal(1,"helper overwrote live job");
  per_split[dut.owner]=per_split[dut.owner]+1;
  if(per_split[dut.owner]>1) $fatal(1,"unexpected duplicate split");
  total_splits=total_splits+1;
  if(|(live & ~allowed)) mixed_splits=mixed_splits+1;
 end
 for(m=0;m<4;m=m+1) if(result_valid[m]&&result_ready[m]) begin
  if(!live[m]) $fatal(1,"unexpected or helper result on %0d",m);
  for(l=0;l<4;l=l+1)
   if($signed(result[128*m+32*l+:32])!==expected[m][l])
    $fatal(1,"arithmetic mismatch tile=%0d lane=%0d got=%0d expected=%0d",m,l,$signed(result[128*m+32*l+:32]),expected[m][l]);
  if(per_split[m]!=(allowed[m]?1:0)) $fatal(1,"split count mismatch tile=%0d allowed=%0d count=%0d",m,allowed[m],per_split[m]);
  live[m]=0;allowed[m]=0;received=received+1;
 end
end
task enter_adaptive;
begin
 @(negedge clk);mode_request=1;mode_valid=1;#1;
 if(!mode_ready) $fatal(1,"mode not ready");
 @(negedge clk);mode_valid=0;#1;
 if(!adaptive_mode) $fatal(1,"mode switch failed");
end endtask
task send(input integer cfg,input integer after_cfg,input integer tag);
 integer slot,w,j,p,x,y,acc,side,vec;
begin
 @(negedge clk);cmd_valid=1;auto_enable=cfg;k_len=64;#1;
 if(!cmd_ready) $fatal(1,"expected free slot");
 slot=cmd_tile;
 if(live[slot]) $fatal(1,"allocated live slot");
 live[slot]=1;allowed[slot]=cfg;per_split[slot]=0;
 for(x=0;x<2;x=x+1) for(y=0;y<2;y=y+1) begin
  acc=0;for(p=0;p<64;p=p+1) acc=acc+operand(tag,0,x,p)*operand(tag,1,y,p);
  expected[slot][2*x+y]=acc;
 end
 @(negedge clk);cmd_valid=0;auto_enable=after_cfg;data_valid=1;
 for(w=0;w<32;w=w+1) begin
  side=w/16;vec=(w%16)/8;
  for(j=0;j<8;j=j+1) data_in[8*j+:8]=operand(tag,side,vec,(w%8)*8+j);
  #1;if(!data_ready) $fatal(1,"data not ready word=%0d",w);
  @(negedge clk);
 end
 data_valid=0;
end endtask
task drain(input integer target);
 integer guard;
begin
 guard=0;
 while(!idle || received!=target) begin
  @(negedge clk);guard=guard+1;
  if(guard>300) $fatal(1,"drain timeout target=%0d got=%0d",target,received);
 end
 #1;if(live!=0 || dut.scheduler.auto_job!=0) $fatal(1,"stale owner metadata");
end endtask
initial begin
 repeat(3) @(negedge clk);reset=0;
 enter_adaptive;
 // Accepted disabled, pin subsequently high: must not split.
 send(0,1,1);drain(1);
 // Reuse slot with enabled job, pin low: must split.
 send(1,0,2);drain(2);
 // Two simultaneous jobs with opposite policy. Only the enabled one may split.
 send(0,1,3);send(1,0,4);
 drain(4);
 if(mixed_splits!=1) $fatal(1,"mixed-policy overlap not exercised: %0d",mixed_splits);
 // Reset during execution, clear owner metadata and abandon outstanding job.
 send(1,0,5);
 reset=1;#1;
 if(split_fire) $fatal(1,"split during reset");
 @(negedge clk);live=0;allowed=0;reset=0;#1;
 if(dut.scheduler.auto_job!=0 || !idle) $fatal(1,"reset metadata/idle recovery");
 enter_adaptive;
 send(0,1,6);drain(5);
 if(total_splits!=2) $fatal(1,"unexpected total splits %0d",total_splits);
 $display("REV03 AUTO LATCH PASS completed=%0d splits=%0d mixed_splits=%0d reset_abort=1",received,total_splits,mixed_splits);
 $finish;
end
initial begin #100000;$fatal(1,"global timeout");end
endmodule
