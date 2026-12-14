module origin_task_queue_v053a #(
 parameter DEPTH=16, AW=$clog2(DEPTH)
)(
 input wire clk,reset,
 input wire in_valid, output wire in_ready,
 input wire [15:0] in_tag, input wire signed [7:0] in_a,in_b,
 output reg [AW-1:0] alloc_slot,
 output reg head_valid, output reg [AW-1:0] head_slot,
 input wire [AW-1:0] read_slot,
 output wire read_valid, output wire [31:0] read_data,
 input wire remove_valid, input wire [AW-1:0] remove_slot,
 output wire remove_ready,
 output reg [AW:0] count
);
 reg [DEPTH-1:0] valid;
 reg [31:0] data [0:DEPTH-1];
 reg [AW-1:0] order [0:DEPTH-1];
 integer i,j;
 reg free_found;
 assign in_ready=!reset && count<DEPTH;
 assign remove_ready=!reset && remove_slot<DEPTH && valid[remove_slot];
 assign read_valid=!reset && read_slot<DEPTH && valid[read_slot];
 assign read_data=read_valid ? data[read_slot] : 32'b0;
 wire push=in_valid && in_ready;
 wire pop=remove_valid && remove_ready;
 always @* begin
   alloc_slot=0; free_found=0;
   for(i=0;i<DEPTH;i=i+1)
     if(!valid[i] && !free_found) begin alloc_slot=i; free_found=1; end
   head_valid=!reset && count!=0;
   head_slot=head_valid ? order[0] : 0;
 end
 integer pos;
 always @* begin
   pos=0;
   for(j=0;j<DEPTH;j=j+1)
     if(j<count && order[j]==remove_slot) pos=j;
 end
 integer k;
 always @(posedge clk) begin
   if(reset) begin valid<=0; count<=0; end
   else begin
     if(pop) begin
       valid[remove_slot]<=0;
       for(k=0;k<DEPTH-1;k=k+1)
         if(k>=pos && k+1<count) order[k]<=order[k+1];
     end
     if(push) begin
       valid[alloc_slot]<=1;
       data[alloc_slot]<={in_tag,in_a,in_b};
       order[count-pop]<=alloc_slot;
     end
     case({push,pop})
       2'b10: count<=count+1'b1;
       2'b01: count<=count-1'b1;
       default: count<=count;
     endcase
   end
 end
endmodule
