module origin_hybrid_narrow #(parameter DEPTH=16, AW=$clog2(DEPTH))(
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
 integer lane,i;
 reg [AW-1:0] h,p,s,next_head;
 reg hf,pf,nf;
 reg [7:0] a,b,c,d;
 reg [DEPTH-1:0] candidates;
 always @* begin
   issue_valid=0; issue_slot=0; reserved=0; path_used=0;
   h=0; p=0; s=0; next_head=0; hf=0;pf=0;nf=0; a=0; b=0; c=0; d=0; candidates=0;
   for(lane=0;lane<6;lane=lane+1) begin
     h=0;p=0;next_head=0;hf=0;pf=0;nf=0;
     for(i=0;i<DEPTH;i=i+1) begin
       s=order[i*AW+:AW];
       if(i<count && valid[s] && !reserved[s]) begin
         if(!hf) begin h=s;hf=1;end
         else if(!nf) begin next_head=s;nf=1;end
       end
     end
     if(hf) begin
       reserved[h]=1;
       if(lane<4) begin
         issue_valid[2*lane]=1; issue_slot[2*lane*AW+:AW]=h;
         a=operands_a[h*8+:8]; b=operands_b[h*8+:8];
         if(!nf) path_used[2*lane+:2]=1;
         else begin
           c=operands_a[next_head*8+:8]; d=operands_b[next_head*8+:8];
           if(fast_enable && (a==c || a==d || b==c || b==d)) begin
             p=next_head;pf=1; path_used[2*lane+:2]=2;
           end else begin
             path_used[2*lane+:2]=3;
             for(i=0;i<DEPTH;i=i+1)
               candidates[i]=valid[i] && !reserved[i] &&
                 (a==operands_a[i*8+:8] || a==operands_b[i*8+:8] ||
                  b==operands_a[i*8+:8] || b==operands_b[i*8+:8]);
             for(i=0;i<DEPTH;i=i+1) begin
               s=order[i*AW+:AW];
               if(i<count && !pf && candidates[s]) begin p=s;pf=1;end
             end
           end
         end
         if(pf) begin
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
