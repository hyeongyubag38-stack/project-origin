module origin_task_queue_v053a_tb;
 parameter D=16;
 localparam A=$clog2(D);
 reg clk=0; always #5 clk=~clk;
 reg reset=1,iv=0,rv=0;
 reg [15:0] tag=0;
 reg [7:0] a=0,b=0;
 reg [A-1:0] rs=0,ds=0;
 wire ir,hv,rdv,rr;
 wire [A-1:0] alloc,head;
 wire [31:0] rd;
 wire [A:0] count;
 origin_task_queue_v053a #(.DEPTH(D)) dut(clk,reset,iv,ir,tag,a,b,alloc,hv,head,rs,rdv,rd,rv,ds,rr,count);
 reg [D-1:0] live=0;
 reg [31:0] model[0:D-1];
 integer seq[0:D-1];
 integer n=0,i,j,p,slot,step,seed=42,pushes=0,pops=0,both=0,blocked=0;
 reg push,pop;
 task tick;
 begin
   #1;
   if(count!==n || hv!==(n!=0) || ir!==(n<D)) $fatal(1,"queue status");
   if(n!=0 && head!==seq[0]) $fatal(1,"head order");
   if(rdv!==live[rs] || (rdv && rd!==model[rs])) $fatal(1,"read");
   if(rr!==live[ds]) $fatal(1,"remove ready");
   push=iv&&ir; pop=rv&&rr; slot=alloc;
   if(iv&&!ir) blocked=blocked+1;
   if(push&&pop) both=both+1;
   if(pop) begin
     p=-1;
     for(j=0;j<n;j=j+1) if(seq[j]==ds) p=j;
     if(p<0) $fatal(1,"missing slot");
     for(j=p;j<n-1;j=j+1) seq[j]=seq[j+1];
     n=n-1; live[ds]=0; pops=pops+1;
   end
   if(push) begin
     if(live[slot]) $fatal(1,"duplicate slot");
     live[slot]=1; model[slot]={tag,a,b}; seq[n]=slot; n=n+1; pushes=pushes+1;
   end
   @(posedge clk); #1;
   if(count!==n || hv!==(n!=0)) $fatal(1,"post count");
   if(n!=0 && head!==seq[0]) $fatal(1,"post head");
   @(negedge clk);
 end
 endtask
 initial begin
   repeat(2) @(negedge clk); reset=0;
   for(i=0;i<D+3;i=i+1) begin iv=1; tag=i; a=i; b=~i; tick; end
   iv=0; rv=1; ds=seq[D/2]; tick;
   iv=1; rv=1; ds=seq[0]; tag=16'hface; tick;
   for(step=0;step<10000;step=step+1) begin
     iv=($unsigned($random(seed))%4)!=0;
     rv=($unsigned($random(seed))%4)!=0;
     tag=step; a=$random(seed); b=$random(seed);
     rs=$unsigned($random(seed))%D;
     if(n!=0 && step%4!=0) ds=seq[$unsigned($random(seed))%n];
     else ds=$unsigned($random(seed))%D;
     tick;
   end
   iv=0; rv=1;
   while(n!=0) begin ds=seq[0]; rs=ds; tick; end
   iv=1; rv=0; tick;
   reset=1; @(posedge clk); #1;
   if(count!==0 || hv!==0 || ir!==0) $fatal(1,"reset");
   @(negedge clk); reset=0; iv=0; #1;
   if(!ir || count!==0) $fatal(1,"reset recovery");
   if(!both || !blocked) $fatal(1,"coverage");
   $display("QUEUE DEPTH=%0d PASS pushes=%0d pops=%0d simultaneous=%0d blocked=%0d",D,pushes,pops,both,blocked);
   $finish;
 end
endmodule
