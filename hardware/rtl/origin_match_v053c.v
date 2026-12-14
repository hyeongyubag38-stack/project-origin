module origin_match_v053c #(parameter DEPTH=16, AW=$clog2(DEPTH))(
 input wire [DEPTH*AW-1:0] order,
 input wire [AW:0] count,
 input wire [DEPTH-1:0] valid,
 input wire [DEPTH*8-1:0] operands_a,operands_b,
 input wire [256*DEPTH-1:0] bitmap,
 output reg [9:0] issue_valid,
 output reg [10*AW-1:0] issue_slot,
 output reg [DEPTH-1:0] reserved
);
 integer lane,i,h,p,s;
 reg [7:0] a,b;
 reg [DEPTH-1:0] candidates;
 always @* begin
   issue_valid=0; issue_slot=0; reserved=0;
   h=-1; p=-1; s=0; a=0; b=0; candidates=0;
   for(lane=0;lane<6;lane=lane+1) begin
     h=-1; p=-1;
     for(i=0;i<DEPTH;i=i+1) begin
       s=order[i*AW+:AW];
       if(i<count && h<0 && valid[s] && !reserved[s]) h=s;
     end
     if(h>=0) begin
       reserved[h]=1;
       if(lane<4) begin
         issue_valid[2*lane]=1; issue_slot[(2*lane)*AW+:AW]=h;
         a=operands_a[h*8+:8]; b=operands_b[h*8+:8];
         candidates=(bitmap[a*DEPTH+:DEPTH]|bitmap[b*DEPTH+:DEPTH]) & valid & ~reserved;
         for(i=0;i<DEPTH;i=i+1) begin
           s=order[i*AW+:AW];
           if(i<count && p<0 && candidates[s]) p=s;
         end
         if(p>=0) begin
           reserved[p]=1; issue_valid[2*lane+1]=1;
           issue_slot[(2*lane+1)*AW+:AW]=p;
         end
       end else begin
         issue_valid[lane+4]=1; issue_slot[(lane+4)*AW+:AW]=h;
       end
     end
   end
 end
endmodule
