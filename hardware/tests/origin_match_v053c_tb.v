module origin_match_v053c_tb;
 parameter D=16;
 localparam A=$clog2(D);
 reg [D*A-1:0] order;
 reg [A:0] count;
 reg [D-1:0] valid,used;
 reg [D*8-1:0] aa,bb;
 reg [256*D-1:0] bitmap;
 wire [9:0] iv;
 wire [10*A-1:0] slots;
 wire [D-1:0] reserved;
 reg [9:0] ev;
 reg [10*A-1:0] es;
 integer seq[0:D-1];
 integer i,j,k,t,h,p,l,n,seed=42,step,peak=0,issued,total=0,packed_count=0;
 reg [7:0] x,y,u,v;
 origin_match_v053c #(.DEPTH(D)) dut(order,count,valid,aa,bb,bitmap,iv,slots,reserved);
 initial begin
   for(step=0;step<1000;step=step+1) begin
     order=0; valid=0; aa=0; bb=0; bitmap=0;
     for(i=0;i<D;i=i+1) seq[i]=i;
     for(i=D-1;i>0;i=i-1) begin
       j=$unsigned($random(seed))%(i+1); t=seq[i]; seq[i]=seq[j]; seq[j]=t;
     end
     n=step%8==0 ? D : step%8==1 ? 0 : $unsigned($random(seed))%(D+1);
     count=n;
     for(i=0;i<n;i=i+1) begin
       k=seq[i]; order[i*A+:A]=k; valid[k]=1;
       x=$random(seed); y=$random(seed);
       case(step%8)
         0: x=8'h80;
         2: y=x;
         3: begin x=i; y=i; end
         4: begin x=8'h7f; y=8'h80; end
       endcase
       aa[k*8+:8]=x; bb[k*8+:8]=y;
       bitmap[x*D+k]=1; bitmap[y*D+k]=1;
     end
     used=0; ev=0; es=0;
     for(l=0;l<6;l=l+1) begin
       h=-1; p=-1;
       for(i=0;i<n;i=i+1) if(h<0 && !used[seq[i]]) h=seq[i];
       if(h>=0) begin
         used[h]=1;
         j=l<4 ? 2*l : l+4;
         ev[j]=1; es[j*A+:A]=h;
         if(l<4) begin
           x=aa[h*8+:8]; y=bb[h*8+:8];
           for(i=0;i<n;i=i+1) begin
             k=seq[i]; u=aa[k*8+:8]; v=bb[k*8+:8];
             if(p<0 && !used[k] && (x==u || x==v || y==u || y==v)) p=k;
           end
           if(p>=0) begin used[p]=1; ev[j+1]=1; es[(j+1)*A+:A]=p; packed_count=packed_count+1; end
         end
       end
     end
     #1;
     if(iv!==ev || slots!==es || reserved!==used) $fatal(1,"matching mismatch depth=%0d step=%0d",D,step);
     issued=0;
     for(i=0;i<10;i=i+1) if(iv[i]) issued=issued+1;
     total=total+issued; if(issued>peak) peak=issued;
   end
   if(peak!=(D<10?D:10) || packed_count==0) $fatal(1,"coverage");
   $display("MATCH DEPTH=%0d PASS snapshots=1000 issued=%0d packed=%0d peak=%0d",D,total,packed_count,peak);
   $finish;
 end
endmodule
