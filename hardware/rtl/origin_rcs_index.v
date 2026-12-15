module origin_rcs_index #(parameter DEPTH=16, AW=$clog2(DEPTH), PORTS=4, MERGE=1)(
 input wire clk,reset,
 input wire [PORTS-1:0] update_valid,update_set,
 input wire [PORTS*AW-1:0] update_slot,
 input wire [PORTS*8-1:0] update_key,
 input wire [7:0] query_a,query_b,
 output wire [DEPTH-1:0] match_mask
);
 reg [DEPTH-1:0] rows[0:255];
 integer k,p;
 reg [DEPTH-1:0] set_mask,clear_mask,next_row;
 always @(posedge clk) begin
 for(k=0;k<256;k=k+1) begin
 if(reset) rows[k]<=0;
 else begin
 if(MERGE) begin
 set_mask=0;clear_mask=0;
 for(p=0;p<PORTS;p=p+1) if(update_valid[p] && update_key[p*8+:8]==k) begin
 set_mask[update_slot[p*AW+:AW]]=update_set[p];
 clear_mask[update_slot[p*AW+:AW]]=!update_set[p];
 end
 rows[k]<=(rows[k]&~clear_mask)|set_mask;
 end else begin
 next_row=rows[k];
 for(p=0;p<PORTS;p=p+1) if(update_valid[p] && update_key[p*8+:8]==k)
 next_row[update_slot[p*AW+:AW]]=update_set[p];
 rows[k]<=next_row;
 end
 end
 end
 end
 assign match_mask=rows[query_a]|rows[query_b];
endmodule
