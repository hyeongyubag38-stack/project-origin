module origin_multi_index_v053d2_tb;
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
 wire [256*D-1:0] bitmap;
 reg [256*D-1:0] expected;
 integer i,j,s,step,seed=42,adds=0,removes=0,reuse=0,checks=0,peak_in=0,peak_out=0,ni,no;
 reg [7:0] a,b;
 origin_multi_queue_v053d1 #(.DEPTH(D)) q(clk,reset,iv,id,ready,alloc,retire,retired,valid,data,order,count);
 origin_multi_index_v053d2 #(.DEPTH(D)) idx(clk,reset,retired,iv&ready,alloc,id,bitmap);
 task check_state;
 begin
   expected=0;
   for(j=0;j<D;j=j+1) if(valid[j]) begin
     a=data[j*32+8+:8]; b=data[j*32+:8];
     expected[a*D+j]=1; expected[b*D+j]=1;
   end
   if(bitmap!==expected) $fatal(1,"bitmap mismatch depth=%0d step=%0d",D,step);
   checks=checks+1;
 end
 endtask
 task tick;
 begin
   #1; ni=0; no=0;
   for(j=0;j<D;j=j+1) if(retired[j]) no=no+1;
   for(j=0;j<I;j=j+1) if(iv[j]&&ready[j]) begin
     ni=ni+1; s=alloc[j*A+:A]; if(retired[s]) reuse=reuse+1;
   end
   adds=adds+ni; removes=removes+no;
   if(ni>peak_in) peak_in=ni;
   if(no>peak_out) peak_out=no;
   @(posedge clk); #1; check_state;
   @(negedge clk);
 end
 endtask
 initial begin
   repeat(2) @(negedge clk); check_state; reset=0;
   iv='1; id=0;
   while(count<D) tick;
   retire=0; for(i=0;i<D&&i<10;i=i+1) retire[order[i*A+:A]]=1;
   id='1; tick;
   for(step=0;step<3000;step=step+1) begin
     iv=$random(seed); retire=0;
     for(i=0;i<I;i=i+1) begin
       id[i*32+:32]=$random(seed);
       if(step%5==0) id[i*32+:16]=16'h8080;
       if(step%5==1) id[i*32+:16]=16'h007f;
     end
     for(i=0;i<step%11 && i<count;i=i+1)
       retire[order[($unsigned($random(seed))%count)*A+:A]]=1;
     tick;
   end
   iv=0;
   while(count>0) begin retire=0; for(i=0;i<count&&i<10;i=i+1) retire[order[i*A+:A]]=1; tick; end
   if(adds!=removes || reuse==0 || peak_in!=(D<I?D:I) || peak_out!=(D<10?D:10)) $fatal(1,"coverage");
   iv='1; retire=0; tick;
   reset=1; @(posedge clk); #1; check_state;
   $display("MULTI INDEX DEPTH=%0d PASS checks=%0d adds=%0d removes=%0d reuse=%0d peak_in=%0d peak_out=%0d",D,checks,adds,removes,reuse,peak_in,peak_out);
   $finish;
 end
endmodule
