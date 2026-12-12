module origin_pe_v09(input wire clk,reset,enable,
input wire signed [7:0] a,b,input wire av,bv,
output reg signed [7:0] ar,bd,output reg arv,bdv,
output wire signed [31:0] c);
origin_mac_v08 mac(clk,reset,enable && av && bv,a,b,c);
always @(posedge clk) begin
if(reset) begin ar<=0;bd<=0;arv<=0;bdv<=0;end
else if(enable) begin ar<=a;bd<=b;arv<=av;bdv<=bv;end
end
endmodule
module origin_systolic_v09(input wire clk,reset,enable,
input wire signed [7:0] a0,a1,b0,b1,
input wire av0,av1,bv0,bv1,
output wire signed [31:0] c00,c01,c10,c11);
wire signed [7:0] ar00,ar10,bd00,bd01;
wire arv00,arv10,bdv00,bdv01;
origin_pe_v09 p00(clk,reset,enable,a0,b0,av0,bv0,ar00,bd00,arv00,bdv00,c00);
origin_pe_v09 p01(clk,reset,enable,ar00,b1,arv00,bv1,,bd01,,bdv01,c01);
origin_pe_v09 p10(clk,reset,enable,a1,bd00,av1,bdv00,ar10,,arv10,,c10);
origin_pe_v09 p11(clk,reset,enable,ar10,bd01,arv10,bdv01,,,,,c11);
endmodule
