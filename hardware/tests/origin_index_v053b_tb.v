module origin_index_v053b_tb;
 parameter D=16;
 localparam A=$clog2(D);
 reg clk=0; always #5 clk=~clk;
 reg reset=1,ins=0,del=0;
 reg [A-1:0] islot=0,dslot=0;
 reg [7:0] ia=0,ib=0,da=0,db=0,qa=0,qb=0;
 reg [D-1:0] exclude=0,live=0,expected;
 wire [D-1:0] candidates;
 reg [D*A-1:0] order=0;
 reg [A:0] count=0;
 wire found;
 wire [A-1:0] slot;
 reg [7:0] ma[0:D-1],mb[0:D-1];
 integer seq[0:D-1];
 integer n=0,i,j,k,p,step,seed=42,first,checks=0,both=0;
 origin_index_v053b #(.DEPTH(D)) dut(clk,reset,ins,del,islot,dslot,ia,ib,da,db,qa,qb,exclude,candidates);
 origin_index_select_v053b #(.DEPTH(D)) sel(order,count,candidates,found,slot);
 task check;
 begin
   expected=0; order=0; count=n;
   for(j=0;j<D;j=j+1)
     if(live[j] && !exclude[j] && (ma[j]==qa || ma[j]==qb || mb[j]==qa || mb[j]==qb)) expected[j]=1;
   first=-1;
   for(j=0;j<n;j=j+1) begin
     order[j*A+:A]=seq[j];
     if(first<0 && expected[seq[j]]) first=seq[j];
   end
   #1;
   if(candidates!==expected || found!==(first>=0)) $fatal(1,"bitmap mismatch step=%0d",step);
   if(first>=0 && slot!==first[A-1:0]) $fatal(1,"priority mismatch");
   checks=checks+1;
 end
 endtask
 task tick;
 begin
   @(posedge clk);
   if(del) begin
     live[dslot]=0; p=-1;
     for(j=0;j<n;j=j+1) if(seq[j]==dslot) p=j;
     if(p<0) $fatal(1,"model delete");
     for(j=p;j<n-1;j=j+1) seq[j]=seq[j+1];
     n=n-1;
   end
   if(ins) begin
     if(live[islot]) $fatal(1,"model insert");
     live[islot]=1; ma[islot]=ia; mb[islot]=ib; seq[n]=islot; n=n+1;
   end
   if(ins&&del) both=both+1;
   #1; check;
   @(negedge clk);
 end
 endtask
 initial begin
   repeat(2) @(negedge clk); reset=0;
   for(i=0;i<D;i=i+1) begin
     ins=1; del=0; islot=D-1-i; ia=i; ib=i%2 ? i : 8'h80; qa=ia; qb=ib; tick;
   end
   for(step=0;step<10000;step=step+1) begin
     del=n>0 && ($unsigned($random(seed))%4!=0);
     dslot=0; da=0; db=0;
     if(del) begin dslot=seq[$unsigned($random(seed))%n]; da=ma[dslot]; db=mb[dslot]; end
     ins=0;
     if($unsigned($random(seed))%4!=0) begin
       k=$unsigned($random(seed))%D;
       for(i=0;i<D;i=i+1)
         if(!ins && (!live[(k+i)%D] || (del && (k+i)%D==dslot))) begin ins=1; islot=(k+i)%D; end
     end
     ia=$random(seed); ib=step%3==0 ? ia : $random(seed);
     qa=$random(seed); qb=step%2 ? qa : $random(seed);
     if(n>0 && step%3==0) qa=ma[seq[0]];
     exclude=0;
     if(n>0 && step%2==0) exclude[seq[0]]=1;
     tick;
   end
   ins=0; del=0; exclude=0;
   for(i=0;i<256;i=i+1) begin qa=i; qb=i; check; end
   reset=1; @(posedge clk); #1; live=0; n=0;
   @(negedge clk); reset=0;
   for(i=0;i<256;i=i+1) begin qa=i; qb=i; check; end
   if(!both) $fatal(1,"coverage");
   $display("INDEX DEPTH=%0d PASS checks=%0d simultaneous=%0d",D,checks,both);
   $finish;
 end
endmodule
