module origin_multi_index_v053d2 #(parameter DEPTH=16, AW=$clog2(DEPTH), IN=12)(
 input wire clk,reset,
 input wire [DEPTH-1:0] retired,
 input wire [IN-1:0] accepted,
 input wire [IN*AW-1:0] alloc_slot,
 input wire [IN*32-1:0] in_data,
 output reg [256*DEPTH-1:0] bitmap
);
 reg [256*DEPTH-1:0] next_bitmap;
 integer v,j,s;
 reg [7:0] a,b;
 always @* begin
   next_bitmap=bitmap; s=0; a=0; b=0;
   for(v=0;v<256;v=v+1)
     next_bitmap[v*DEPTH+:DEPTH]=bitmap[v*DEPTH+:DEPTH] & ~retired;
   for(j=0;j<IN;j=j+1) begin
     if(accepted[j]) begin
       s=alloc_slot[j*AW+:AW];
       a=in_data[j*32+8+:8]; b=in_data[j*32+:8];
       next_bitmap[a*DEPTH+s]=1;
       next_bitmap[b*DEPTH+s]=1;
     end
   end
 end
 always @(posedge clk)
   if(reset) bitmap<=0;
   else bitmap<=next_bitmap;
endmodule
