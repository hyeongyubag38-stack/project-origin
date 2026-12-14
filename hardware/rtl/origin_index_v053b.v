module origin_index_v053b #(parameter DEPTH=16, AW=$clog2(DEPTH))(
 input wire clk,reset,
 input wire insert,erase,
 input wire [AW-1:0] insert_slot,erase_slot,
 input wire [7:0] insert_a,insert_b,erase_a,erase_b,
 input wire [7:0] query_a,query_b,
 input wire [DEPTH-1:0] exclude,
 output wire [DEPTH-1:0] candidates
);
 reg [DEPTH-1:0] bitmap[0:255];
 integer i;
 always @(posedge clk) begin
   if(reset) for(i=0;i<256;i=i+1) bitmap[i]<=0;
   else begin
     if(erase) begin
       bitmap[erase_a][erase_slot]<=0;
       bitmap[erase_b][erase_slot]<=0;
     end
     if(insert) begin
       bitmap[insert_a][insert_slot]<=1;
       bitmap[insert_b][insert_slot]<=1;
     end
   end
 end
 assign candidates=reset ? {DEPTH{1'b0}} :
 (bitmap[query_a]|bitmap[query_b]) & ~exclude;
endmodule

module origin_index_select_v053b #(parameter DEPTH=16, AW=$clog2(DEPTH))(
 input wire [DEPTH*AW-1:0] order,
 input wire [AW:0] count,
 input wire [DEPTH-1:0] candidates,
 output reg found,
 output reg [AW-1:0] slot
);
 integer i;
 always @* begin
   found=0; slot=0;
   for(i=0;i<DEPTH;i=i+1)
     if(i<count && !found && candidates[order[i*AW+:AW]]) begin
       found=1; slot=order[i*AW+:AW];
     end
 end
endmodule
