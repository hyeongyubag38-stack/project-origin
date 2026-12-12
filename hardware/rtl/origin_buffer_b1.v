// Packed lane-major memory. Two 512-byte banks; merged jobs own both.
module origin_buffer_b1(
input wire clk,reset,configure,merged,bank,wr_en,
input wire [1:0] mode,input wire [6:0] k_len,
input wire [9:0] wr_offset,
input wire [7:0] wr_data,
input wire [9:0] rd_offset,
output reg [7:0] rd_data,
output reg error,configured,
output reg [10:0] size_bytes);
reg [7:0] mem0[0:511],mem1[0:511];
reg active_merged,active_bank;
wire [10:0] needed=(mode==0)?({4'b0,k_len}<<4):({4'b0,k_len}<<3);
wire [10:0] wa={1'b0,wr_offset}+(active_merged?0:(active_bank?512:0));
wire [10:0] ra={1'b0,rd_offset}+(active_merged?0:(active_bank?512:0));
always @* begin
rd_data=0;
if(configured && rd_offset<size_bytes)
if(ra<512) rd_data=mem0[ra[8:0]];
else rd_data=mem1[ra[8:0]];
end
always @(posedge clk) begin
if(reset) begin configured<=0;error<=0;size_bytes<=0;active_merged<=0;active_bank<=0;end
else begin
error<=0;
if(configure) begin
if(wr_en || mode==3 || k_len==0 || k_len>64 || merged!=(needed>512) || (merged && bank)) error<=1;
else begin configured<=1;size_bytes<=needed;active_merged<=merged;active_bank<=bank;end
end else if(wr_en) begin
if(!configured || wr_offset>=size_bytes) error<=1;
else if(wa<512) mem0[wa[8:0]]<=wr_data;
else mem1[wa[8:0]]<=wr_data;
end
end end
endmodule
