module origin_multi_queue_v053d1_tb;
 parameter D=16;
 localparam A=$clog2(D), I=12;
 reg clk=0; always #5 clk=~clk;
 reg reset=1;
 reg [I-1:0] iv=0;
 reg [I*32-1:0] id=0;
 reg [D-1:0] retire=0;
 wire [I-1:0] ready;
 wire [I*A-1:0] alloc;
 wire [D-1:0] retired,valid;
 wire [D*32-1:0] data;
 wire [D*A-1:0] order;
 wire [A:0] count;
 origin_multi_queue_v053d1 #(.DEPTH(D)) dut(clk,reset,iv,id,ready,alloc,retire,retired,valid,data,order,count);
 reg [D-1:0] live=0;
 reg [31:0] model[0:D-1];
 integer seq[0:D-1];
 integer n=0,i,j,k,f,s,m,step,seed=42,added,removed,peak_in=0,peak_out=0,total_in=0,total_out=0,reuse=0,blocked=0;
 reg [D-1:0] old_live;
 task tick;
 begin
   #1;
   if(retired!==(retire&live)) $fatal(1,"retire mask");
   old_live=live; m=0; removed=0; added=0;
   for(j=0;j<n;j=j+1) begin
     s=seq[j];
     if(retire[s]) begin live[s]=0; removed=removed+1; end
     else begin seq[m]=s; m=m+1; end
   end
   n=m;
   for(j=0;j<I;j=j+1) begin
     f=-1;
     for(k=0;k<D;k=k+1) if(f<0&&!live[k]) f=k;
     if(ready[j]!==(f>=0)) $fatal(1,"ready");
     if(f>=0 && alloc[j*A+:A]!==f[A-1:0]) $fatal(1,"alloc");
     if(iv[j] && f<0) blocked=blocked+1;
     if(iv[j] && f>=0) begin
       if(old_live[f]) reuse=reuse+1;
       live[f]=1; model[f]=id[j*32+:32]; seq[n]=f; n=n+1; added=added+1;
     end
   end
   total_in=total_in+added; total_out=total_out+removed;
   if(added>peak_in) peak_in=added;
   if(removed>peak_out) peak_out=removed;
   @(posedge clk); #1;
   if(valid!==live || count!==n) $fatal(1,"state");
   for(j=0;j<n;j=j+1) begin
     s=seq[j];
     if(order[j*A+:A]!==s[A-1:0] || data[s*32+:32]!==model[s]) $fatal(1,"order/data");
   end
   @(negedge clk);
 end
 endtask
 initial begin
   repeat(2) @(negedge clk); reset=0;
   iv='1;
   while(n<D) begin for(i=0;i<I;i=i+1) id[i*32+:32]=$random(seed); tick; end
   tick;
   retire=0; for(i=0;i<D && i<10;i=i+1) retire[seq[i]]=1;
   tick;
   for(step=0;step<3000;step=step+1) begin
     iv=$random(seed); retire=0;
     for(i=0;i<I;i=i+1) id[i*32+:32]=$random(seed);
     for(i=0;i<step%11;i=i+1) begin
       if(n>0 && i%2==0) retire[seq[$unsigned($random(seed))%n]]=1;
       else retire[$unsigned($random(seed))%D]=1;
     end
     tick;
   end
   iv=0;
   while(n>0) begin retire=0; for(i=0;i<n && i<10;i=i+1) retire[seq[i]]=1; tick; end
   if(total_in!=total_out || peak_in!=(D<I?D:I) || peak_out!=(D<10?D:10) || !reuse || !blocked) $fatal(1,"coverage");
   iv='1; retire=0; tick;
   reset=1; @(posedge clk); #1;
   if(valid!==0 || count!==0 || ready!==0) $fatal(1,"reset");
   $display("MULTI QUEUE DEPTH=%0d PASS inputs=%0d outputs=%0d peak_in=%0d peak_out=%0d reuse=%0d blocked=%0d",D,total_in,total_out,peak_in,peak_out,reuse,blocked);
   $finish;
 end
endmodule
