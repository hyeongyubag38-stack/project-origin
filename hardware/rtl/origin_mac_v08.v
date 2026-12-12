module origin_mac_v08(input wire clk, reset, enable,
input wire signed [7:0] a,b, output reg signed [31:0] accumulator);
wire signed [15:0] product = a*b;
wire signed [31:0] extended_product = {{16{product[15]}},product};
always @(posedge clk) begin
if(reset) accumulator <= 32'sd0;
else if(enable) accumulator <= accumulator + extended_product;
end
endmodule
