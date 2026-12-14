module origin_hybrid_v053d3_tb;
 parameter D=16;
 localparam A=$clog2(D);
 reg [D*A-1:0] order;
 reg [A:0] count;
 reg [D-1:0] valid;
 reg [D*8-1:0] aa,bb;
 reg [256*D-1:0] bitmap;
 reg fast_enable;
 wire [9:0] iv,ref_iv;
 wire [10*A-1:0] slots,ref_slots;
 wire [D-1:0] reserved,ref_reserved;
 wire [7:0] paths;
 integer seq[0:D-1];
 integer i,j,k,t,n,step,mode,seed=42,l,head,second,expected_path;
 integer bypass=0,fast=0,indexed=0,peak=0,issued,checks=0;
 reg [D-1:0] used;
 reg [7:0] x,y,u,v;
 origin_hybrid_v053d3 #(.DEPTH(D)) dut(order,count,valid,aa,bb,bitmap,fast_enable,iv,slots,reserved,paths);
 origin_match_v053c #(.DEPTH(D)) ref_dut(order,count,valid,aa,bb,bitmap,ref_iv,ref_slots,ref_reserved);
 initial begin
   for(step=0;step<1000;step=step+1) begin
     order=0; valid=0; aa=0; bb=0; bitmap=0;
     for(i=0;i<D;i=i+1) seq[i]=i;
     for(i=D-1;i>0;i=i-1) begin j=$unsigned($random(seed))%(i+1); t=seq[i]; seq[i]=seq[j]; seq[j]=t; end
     case(step%8)
       0: n=D;
       1: n=0;
       2: n=1;
       default: n=$unsigned($random(seed))%(D+1);
     endcase
     count=n;
     for(i=0;i<n;i=i+1) begin
       k=seq[i]; order[i*A+:A]=k; valid[k]=1;
       x=$random(seed); y=$random(seed);
       case(step%8)
         0: x=8'h80;
         3: y=x;
         4: begin x=i; y=i; end
         5: begin x=8'h7f; y=8'h80; end
       endcase
       aa[k*8+:8]=x; bb[k*8+:8]=y; bitmap[x*D+k]=1; bitmap[y*D+k]=1;
     end
     for(mode=0;mode<2;mode=mode+1) begin
       fast_enable=mode; #1;
       if(iv!==ref_iv || slots!==ref_slots || reserved!==ref_reserved) $fatal(1,"dispatch mismatch depth=%0d step=%0d mode=%0d",D,step,mode);
       used=0; issued=0;
       for(l=0;l<4;l=l+1) begin
         head=-1; second=-1;
         for(i=0;i<n;i=i+1) if(!used[seq[i]]) begin
           if(head<0) head=seq[i]; else if(second<0) second=seq[i];
         end
         expected_path=0;
         if(head>=0) begin
           if(second<0) expected_path=1;
           else begin
             x=aa[head*8+:8]; y=bb[head*8+:8]; u=aa[second*8+:8]; v=bb[second*8+:8];
             expected_path=(mode && (x==u||x==v||y==u||y==v))?2:3;
           end
         end
         if(paths[l*2+:2]!==expected_path[1:0]) $fatal(1,"path mismatch");
         case(expected_path)
           1: bypass=bypass+1;
           2: fast=fast+1;
           3: indexed=indexed+1;
         endcase
         if(iv[2*l]) used[slots[2*l*A+:A]]=1;
         if(iv[2*l+1]) used[slots[(2*l+1)*A+:A]]=1;
       end
       for(i=0;i<10;i=i+1) if(iv[i]) issued=issued+1;
       if(issued>peak) peak=issued;
       checks=checks+1;
     end
   end
   if(!bypass || !fast || !indexed || peak!=(D<10?D:10)) $fatal(1,"coverage");
   $display("HYBRID DEPTH=%0d PASS checks=%0d bypass=%0d fast=%0d indexed=%0d peak=%0d",D,checks,bypass,fast,indexed,peak);
   $finish;
 end
endmodule
