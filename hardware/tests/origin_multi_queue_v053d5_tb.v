module origin_multi_queue_v053d5_tb;
 parameter D=16;
 localparam A=$clog2(D), I=12;
 reg clk=0; always #5 clk=~clk;
 reg reset=1;
 reg [I-1:0] iv=0;
 reg [I*32-1:0] id=0;
 reg [D-1:0] retire=0, fixed_retire=0;
 wire [I-1:0] ready, fixed_ready;
 wire [I*A-1:0] alloc,fixed_alloc;
 wire [D-1:0] retired,valid,fixed_retired,fixed_valid;
 wire [D*32-1:0] data,fixed_data;
 wire [D*A-1:0] order,fixed_order;
 wire [A:0] count,fixed_count;
 origin_multi_queue_v053d5 #(.DEPTH(D)) dut(clk,reset,iv,id,ready,alloc,retire,retired,valid,data,order,count);
 origin_multi_queue_v053d1 #(.DEPTH(D)) baseline(clk,reset,iv,id,fixed_ready,fixed_alloc,fixed_retire,fixed_retired,fixed_valid,fixed_data,fixed_order,fixed_count);
 wire [256*D-1:0] bitmap;
 origin_multi_index_v053d2 #(.DEPTH(D)) idx(clk,reset,retired,iv&ready,alloc,id,bitmap);
 reg [255*D+D-1:0] expected_bitmap;
 reg [31:0] model[0:D-1];
 integer seq[0:D-1];
 reg [D-1:0] live;
 integer rr_hits[0:I-1],fixed_hits[0:I-1],waits[0:I-1];
 integer cursor=0,n=0,i,j,k,p,s,f,m,step,seed=42,adds=0,outs=0,max_wait=0,rr_min,fixed_min;
 reg [I-1:0] expected_ready;
 task tick;
 begin
   #1;
   m=0;
   for(j=0;j<n;j=j+1) begin
     s=seq[j];
     if(retire[s]) begin live[s]=0;outs=outs+1;end
     else begin seq[m]=s;m=m+1;end
   end
   n=m;expected_ready=0;
   p=cursor;
   for(j=0;j<I;j=j+1) begin
     k=(p+j)%I;f=-1;
     for(s=0;s<D;s=s+1) if(!live[s]&&f<0) f=s;
     if(f>=0) begin
       expected_ready[k]=1;
       if(alloc[k*A+:A]!==f[A-1:0]) $fatal(1,"allocation");
       if(iv[k]) begin
         live[f]=1;model[f]=id[k*32+:32];seq[n]=f;n=n+1;adds=adds+1;cursor=(k+1)%I;
       end
     end
   end
   if(ready!==expected_ready) $fatal(1,"ready");
   @(posedge clk);#1;
   if(valid!==live || count!==n) $fatal(1,"state");
   expected_bitmap=0;
   for(j=0;j<n;j=j+1) begin
     s=seq[j];
     if(order[j*A+:A]!==s[A-1:0] || data[s*32+:32]!==model[s]) $fatal(1,"order/data");
     expected_bitmap[model[s][15:8]*D+s]=1;
     expected_bitmap[model[s][7:0]*D+s]=1;
   end
   if(bitmap!==expected_bitmap) $fatal(1,"bitmap");
   @(negedge clk);
 end
 endtask
 initial begin
   live=0;
   for(i=0;i<I;i=i+1) begin rr_hits[i]=0;fixed_hits[i]=0;waits[i]=0;end
   repeat(2) @(negedge clk);reset=0;iv='1;
   while(count<D) tick;
   // Saturated queues, exactly one free slot each cycle.
   for(step=0;step<240;step=step+1) begin
     retire=0;fixed_retire=0;
     retire[order[0+:A]]=1;fixed_retire[fixed_order[0+:A]]=1;
     #1;
     for(i=0;i<I;i=i+1) begin
       if(ready[i]) begin rr_hits[i]=rr_hits[i]+1;waits[i]=0;end
       else begin waits[i]=waits[i]+1;if(waits[i]>max_wait) max_wait=waits[i];end
       if(fixed_ready[i]) fixed_hits[i]=fixed_hits[i]+1;
     end
     tick;
   end
   rr_min=240;fixed_min=240;
   for(i=0;i<I;i=i+1) begin
     if(rr_hits[i]!=20) $fatal(1,"fairness port %0d hits %0d",i,rr_hits[i]);
     if(rr_hits[i]<rr_min) rr_min=rr_hits[i];
     if(fixed_hits[i]<fixed_min) fixed_min=fixed_hits[i];
   end
   if(max_wait>11 || fixed_min!=0) $fatal(1,"fairness bound");
   for(step=0;step<3000;step=step+1) begin
     iv=$random(seed);retire=0;fixed_retire=0;
     for(i=0;i<I;i=i+1) id[i*32+:32]=$random(seed);
     for(i=0;i<step%11&&i<count;i=i+1) retire[order[($unsigned($random(seed))%count)*A+:A]]=1;
     tick;
   end
   iv=0;
   while(count>0) begin retire=0;for(i=0;i<count&&i<10;i=i+1) retire[order[i*A+:A]]=1;tick;end
   if(adds!=outs) $fatal(1,"conservation");
   reset=1;@(posedge clk);#1;
   if(count!==0 || bitmap!==0 || dut.cursor!==0) $fatal(1,"reset");
   $display("ROUND ROBIN DEPTH=%0d PASS adds=%0d outs=%0d rr_min=%0d fixed_min=%0d max_wait=%0d",D,adds,outs,rr_min,fixed_min,max_wait);
   $finish;
 end
endmodule
