module origin_adaptive_b34(
input wire clk, reset,
input wire [3:0] links, tile_clear, tile_enable,
input wire [63:0] a_in,b_in,
input wire [7:0] a_valid,b_valid,
output wire config_valid, control_valid,
output wire [511:0] result);
assign config_valid = links==0 || links==1 || links==2 || links==4 || links==8 || links==3 || links==12 || links==15;
wire [7:0] controls={tile_clear,tile_enable};
assign control_valid = config_valid &&
(!links[0] || (controls[0]==controls[1] && controls[4]==controls[5])) &&
(!links[1] || (controls[2]==controls[3] && controls[6]==controls[7])) &&
(!links[2] || (controls[0]==controls[2] && controls[4]==controls[6])) &&
(!links[3] || (controls[1]==controls[3] && controls[5]==controls[7]));
wire signed [7:0] ar[0:15],bd[0:15];
wire avq[0:15],bvq[0:15];
genvar i,j;
generate for(i=0;i<4;i=i+1) begin: rows
for(j=0;j<4;j=j+1) begin: cols
localparam P=4*i+j,T=2*(i/2)+j/2,AI=2*i+j/2,BI=2*j+i/2;
wire signed [7:0] a,b;
wire av,bv;
if(j==0) begin assign a=a_in[8*AI+:8];assign av=a_valid[AI];end
else if(j==2) begin assign a=links[i/2]?ar[P-1]:a_in[8*AI+:8];assign av=links[i/2]?avq[P-1]:a_valid[AI];end
else begin assign a=ar[P-1];assign av=avq[P-1];end
if(i==0) begin assign b=b_in[8*BI+:8];assign bv=b_valid[BI];end
else if(i==2) begin assign b=links[2+j/2]?bd[P-4]:b_in[8*BI+:8];assign bv=links[2+j/2]?bvq[P-4]:b_valid[BI];end
else begin assign b=bd[P-4];assign bv=bvq[P-4];end
reg signed [7:0] aq,bq;
reg va,vb;
assign ar[P]=aq;assign bd[P]=bq;assign avq[P]=va;assign bvq[P]=vb;
wire clear=reset || (control_valid && tile_clear[T]);
wire run=control_valid && tile_enable[T];
always @(posedge clk) begin
if(clear) begin aq<=0;bq<=0;va<=0;vb<=0;end
else if(run) begin aq<=a;bq<=b;va<=av;vb<=bv;end
end
origin_mac_v08 mac(clk,clear,run && av && bv,a,b,result[32*P+:32]);
end end endgenerate
endmodule
