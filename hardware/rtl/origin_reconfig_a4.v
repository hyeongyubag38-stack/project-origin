module origin_reconfig_a4(input wire clk,reset,enable,
input wire [1:0] mode,
input wire [63:0] shared_a_b,
input wire [127:0] independent_a_b,
input wire [7:0] shared_valid,
input wire [15:0] independent_valid,
output wire [511:0] result);
wire signed [7:0] ar[0:15],bd[0:15];
wire arv[0:15],bdv[0:15];
genvar i,j;
generate for(i=0;i<4;i=i+1) begin: rows
for(j=0;j<4;j=j+1) begin: cols
localparam P=4*i+j;
localparam AI=2*i+j/2;
localparam BI=2*j+i/2;
wire signed [7:0] ea=mode==0?independent_a_b[8*AI+:8]:shared_a_b[8*i+:8];
wire signed [7:0] eb=mode==0?independent_a_b[64+8*BI+:8]:shared_a_b[32+8*j+:8];
wire eav=mode==0?independent_valid[AI]:shared_valid[i];
wire ebv=mode==0?independent_valid[8+BI]:shared_valid[4+j];
wire signed [7:0] a,b;
wire av,bv;
if(j==0) begin assign a=ea;assign av=eav;end
else if(j==2) begin assign a=mode==1?ar[P-1]:ea;assign av=mode==1?arv[P-1]:eav;end
else begin assign a=ar[P-1];assign av=arv[P-1];end
if(i==0) begin assign b=eb;assign bv=ebv;end
else if(i==2) begin assign b=mode==1?bd[P-4]:eb;assign bv=mode==1?bdv[P-4]:ebv;end
else begin assign b=bd[P-4];assign bv=bdv[P-4];end
reg signed [7:0] aq,bq;
reg avq,bvq;
assign ar[P]=aq;assign bd[P]=bq;assign arv[P]=avq;assign bdv[P]=bvq;
wire run=enable && mode!=3;
always @(posedge clk) begin
if(reset) begin aq<=0;bq<=0;avq<=0;bvq<=0;end
else if(run) begin aq<=a;bq<=b;avq<=av;bvq<=bv;end
end
origin_mac_v08 mac(clk,reset,run && av && bv,a,b,result[32*P+:32]);
end end endgenerate
endmodule
