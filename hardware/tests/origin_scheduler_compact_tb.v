module origin_scheduler_compact_tb;
 parameter D=16;
 localparam A=$clog2(D), I=12;
 reg clk=0; always #5 clk=~clk;
 reg reset=1,fast_enable=1,issue_ready=0;
 reg [I-1:0] iv=0;
 reg [I*32-1:0] id=0;
 wire [I-1:0] ready;
 wire ov;
 wire [9:0] tv;
 wire [319:0] tasks;
 wire [127:0] operands;
 wire [3:0] packed_mode;
 wire [A:0] count;
 origin_scheduler_compact #(.DEPTH(D)) dut(clk,reset,fast_enable,iv,id,ready,issue_ready,ov,tv,tasks,operands,packed_mode,count);
 wire [I-1:0] ref_ready;
 wire ref_ov;
 wire [9:0] ref_tv;
 wire [319:0] ref_tasks;
 wire [127:0] ref_operands;
 wire [3:0] ref_mode;
 wire [A:0] ref_count;
 origin_scheduler_v053d6 #(.DEPTH(D)) reference_dut(clk,reset,fast_enable,iv,id,ref_ready,issue_ready,ref_ov,ref_tv,ref_tasks,ref_operands,ref_mode,ref_count);
 reg [31:0] model[0:65535];
 reg live[0:65535];
 integer i,j,k,step,seed=42,tag=0,adds=0,outs=0,peak=0,n,stalls=0,pairs=0;
 reg held=0;
 reg [461:0] snapshot;
 reg signed [7:0] a,b,x,y,z;
 reg signed [15:0] expected,actual;
 task tick;
 begin
   #1;
   if({ready,ov,count}!=={ref_ready,ref_ov,ref_count} || (ov && {tv,tasks,operands,packed_mode}!=={ref_tv,ref_tasks,ref_operands,ref_mode})) $fatal(1,"cycle equivalence");
   if(held && (!ov || {tv,tasks,operands,packed_mode}!==snapshot)) $fatal(1,"stall stability");
   held=ov&&!issue_ready;
   snapshot={tv,tasks,operands,packed_mode};
   if(held) stalls=stalls+1;
   if(ov&&issue_ready) begin
     n=0;
     for(j=0;j<10;j=j+1) if(tv[j]) begin
       k=tasks[j*32+16+:16];
       if(!live[k] || model[k]!==tasks[j*32+:32]) $fatal(1,"lost or duplicate tag");
       live[k]=0; outs=outs+1;n=n+1;
       a=tasks[j*32+8+:8]; b=tasks[j*32+:8]; expected=a*b;
       if(j<8) begin
         x=operands[(j/2)*24+:8]; y=operands[(j/2)*24+8+:8]; z=operands[(j/2)*24+16+:8];
         actual=j%2?x*z:x*y;
         if(j%2 && (!tv[j-1] || !packed_mode[j/2])) $fatal(1,"packed flag");
         if(j%2) pairs=pairs+1;
       end else begin
         x=operands[96+(j-8)*16+:8];y=operands[104+(j-8)*16+:8];actual=x*y;
       end
       if(actual!==expected) $fatal(1,"operand alignment");
     end
     if(n>peak) peak=n;
     for(j=0;j<4;j=j+1) if(packed_mode[j]!==tv[2*j+1]) $fatal(1,"mode mismatch");
   end
   for(j=0;j<I;j=j+1) if(iv[j]&&ready[j]) begin
     k=id[j*32+16+:16]; if(live[k]) $fatal(1,"duplicate input");
     live[k]=1;model[k]=id[j*32+:32];adds=adds+1;
   end
   @(posedge clk);#1;
   if(count!==adds-outs) $fatal(1,"conservation");
   @(negedge clk);
 end
 endtask
 initial begin
   for(i=0;i<65536;i=i+1) live[i]=0;
   repeat(2) @(negedge clk);reset=0;
   for(step=0;step<3000;step=step+1) begin
     issue_ready=step<8?0:($unsigned($random(seed))%4!=0);
     fast_enable=step%2;
     for(i=0;i<I;i=i+1) begin
       if(!iv[i]) begin
         iv[i]=step<8 || ($unsigned($random(seed))%4!=0);
         if(iv[i]) begin
           a=step<8 || step%3==0 ? -128:$random(seed); b=$random(seed);
           id[i*32+:32]={tag[15:0],a,b};tag=tag+1;
         end
       end
     end
     #1;
     // Sample accepted inputs before the clock; hold blocked inputs unchanged.
     begin : sample
       reg [I-1:0] accepted;
       accepted=iv&ready;
       tick;
       iv=iv&~accepted;
     end
   end
   issue_ready=1;
   while(|iv || count!=0 || ov) begin
     #1;
     begin : drain
       reg [I-1:0] accepted;
       accepted=iv&ready;
       tick;iv=iv&~accepted;
     end
   end
   if(adds!=outs || !stalls || !pairs || peak!=(D<10?D:10)) $fatal(1,"coverage");
   $display("SCHEDULER DEPTH=%0d PASS adds=%0d outs=%0d pairs=%0d stalls=%0d peak=%0d",D,adds,outs,pairs,stalls,peak);
   $finish;
 end
endmodule
