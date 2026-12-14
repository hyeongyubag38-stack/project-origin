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
// Automatic policy for a single 4x4 output; manual mode supports all partitions.
integer c,step,lane,rows,cols,demand,cost,best,bytes_per_step;
reg [3:0] auto_selected;
wire [3:0] selected = auto_mode ? auto_selected : requested_mask;
always_comb begin
auto_selected=15;
c=0;step=0;lane=0;
best=100000;cost=0;rows=0;cols=0;demand=0;bytes_per_step=0;
if(auto_mode && bandwidth!=0) begin
for(c=0;c<3;c=c+1) begin
rows=(c==0)?4:2;cols=(c==2)?2:4;
cost=1;
for(step=0;step<70;step=step+1) begin
if(step<k_len+rows+cols-2) begin
demand=0;
for(lane=0;lane<4;lane=lane+1) begin
if(lane<rows && step>=lane && step-lane<k_len) demand=demand+1;
if(lane<cols && step>=lane && step-lane<k_len) demand=demand+1;
end
bytes_per_step=demand*(1<<c);
cost=cost+((bytes_per_step==0)?1:((bytes_per_step+bandwidth-1)/bandwidth));
end
end
if(cost<best) begin best=cost;auto_selected=(c==0)?15:((c==1)?3:0);end
end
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
