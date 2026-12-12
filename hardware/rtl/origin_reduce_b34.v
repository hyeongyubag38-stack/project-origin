module origin_reduce_b34(
input wire clk,reset,
input wire request_valid,
output wire request_ready,
input wire [1:0] owner,helper,
input wire [511:0] accumulators,
output reg result_valid,
input wire result_ready,
output reg [127:0] result);
wire adjacent = (owner ^ helper)==2'd1 || (owner ^ helper)==2'd2;
assign request_ready=adjacent && (!result_valid || result_ready);
function [31:0] lane;
input [511:0] values;
input [1:0] tile;
input integer n;
integer p;
begin
p=8*(tile/2)+2*(tile%2)+4*(n/2)+n%2;
lane=values[32*p+:32];
end
endfunction
integer i;
always @(posedge clk) begin
if(reset) begin result_valid<=0;result<=0;end
else begin
if(result_valid && result_ready) result_valid<=0;
if(request_valid && request_ready) begin
for(i=0;i<4;i=i+1)
result[32*i+:32]<=lane(accumulators,owner,i)+lane(accumulators,helper,i);
result_valid<=1;
end
end
end
endmodule
