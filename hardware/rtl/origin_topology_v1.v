module origin_topology_v1(
input wire clk,reset,
input wire request_valid,auto_mode,
input wire [3:0] requested_mask,
input wire [6:0] k_len,
input wire [4:0] bandwidth,
input wire [3:0] tile_busy,
output wire request_ready,
output reg [3:0] links,
output reg changed,error);
function valid_mask(input [3:0] m);
begin valid_mask=(m==0||m==1||m==2||m==3||m==4||m==8||m==12||m==15);end
endfunction
// REV04: exact compressed decision table for the original 4x4 cost policy.
// Domain: K=1..64, BW=1..16; all invalid auto inputs rejected below.
// Derived by enumerating the three original candidate costs (15,3,0)
// in that order, updating only on strictly smaller cost (ties preserved).
// This is deliberately specific to the existing 4x4 topology. Recompute
// and exhaustively check the table before changing geometry/cost semantics.
reg [3:0] auto_selected;
wire [3:0] selected = auto_mode ? auto_selected : requested_mask;
always_comb begin
  auto_selected=4'd15;
  if(auto_mode && k_len>=7'd1 && k_len<=7'd64) begin
    case(bandwidth)
      5'd4: auto_selected=(k_len==7'd1)?4'd3:4'd15;
      5'd5: auto_selected=(k_len==7'd1||k_len==7'd3)?4'd3:4'd15;
      5'd6,5'd7: auto_selected=(k_len<=7'd2)?4'd3:4'd15;
      5'd8,5'd9: auto_selected=(k_len<=7'd4)?4'd0:4'd15;
      5'd10,5'd11: auto_selected=(k_len<=7'd2)?4'd0:((k_len<=7'd4)?4'd3:4'd15);
      5'd12,5'd13,5'd14,5'd15: auto_selected=(k_len<=7'd2)?4'd0:4'd3;
      5'd16: auto_selected=4'd0;
      default: auto_selected=4'd15;
    endcase
  end
end
assign request_ready=(tile_busy==0)&&!reset;
always @(posedge clk) begin
if(reset) begin links<=0;changed<=0;error<=0;end
else begin
changed<=0;error<=0;
if(request_valid && request_ready) begin
if(!valid_mask(selected)||(auto_mode&&(k_len==0||k_len>64||bandwidth==0||bandwidth>16))) error<=1;
else begin changed<=links!=selected;links<=selected;end
end
end
end
endmodule
