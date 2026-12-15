module origin_hybrid_compact #(parameter DEPTH=16, AW=$clog2(DEPTH))(
 input wire [DEPTH*AW-1:0] order,
 input wire [AW:0] count,
 input wire [DEPTH-1:0] valid,
 input wire [DEPTH*8-1:0] operands_a,operands_b,
 input wire fast_enable,
 output reg [9:0] issue_valid,
 output reg [10*AW-1:0] issue_slot,
 output reg [DEPTH-1:0] reserved,
 output reg [7:0] path_used
);
 integer lane,i,h,p,s,next_head;
 reg [7:0] a,b,c,d;
 reg [DEPTH-1:0] candidates;
 always @* begin
   issue_valid=0; issue_slot=0; reserved=0; path_used=0;
   h=-1; p=-1; s=0; next_head=-1; a=0; b=0; c=0; d=0; candidates=0;
   for(lane=0;lane<6;lane=lane+1) begin
     h=-1; p=-1; next_head=-1;
     for(i=0;i<DEPTH;i=i+1) begin
       s=order[i*AW+:AW];
       if(i<count && valid[s] && !reserved[s]) begin
         if(h<0) h=s;
         else if(next_head<0) next_head=s;
       end
     end
     if(h>=0) begin
       reserved[h]=1;
       if(lane<4) begin
         issue_valid[2*lane]=1; issue_slot[2*lane*AW+:AW]=h;
         a=operands_a[h*8+:8]; b=operands_b[h*8+:8];
         if(next_head<0) path_used[2*lane+:2]=1;
         else begin
           c=operands_a[next_head*8+:8]; d=operands_b[next_head*8+:8];
           if(fast_enable && (a==c || a==d || b==c || b==d)) begin
             p=next_head; path_used[2*lane+:2]=2;
           end else begin
             path_used[2*lane+:2]=3;
             for(i=0;i<DEPTH;i=i+1)
               candidates[i]=valid[i] && !reserved[i] &&
                 (a==operands_a[i*8+:8] || a==operands_b[i*8+:8] ||
                  b==operands_a[i*8+:8] || b==operands_b[i*8+:8]);
             for(i=0;i<DEPTH;i=i+1) begin
               s=order[i*AW+:AW];
               if(i<count && p<0 && candidates[s]) p=s;
             end
           end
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
