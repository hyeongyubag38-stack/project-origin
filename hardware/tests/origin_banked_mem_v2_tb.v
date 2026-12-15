module origin_banked_mem_v2_tb;
 parameter B=4,D=256,L=8;
 localparam BW=B>1?$clog2(B):1,AW=D>1?$clog2(D):1;
 reg clk=0;always #5 clk=~clk;
 reg reset=1;
 reg [B-1:0] wv=0;
 reg [B*AW-1:0] wa=0;
 reg [B*8-1:0] wd=0;
 wire [B-1:0] wr;
 reg [L-1:0] rv=0;
 reg [L*BW-1:0] rb=0;
 reg [L*AW-1:0] ra=0;
 wire [L-1:0] rr,sv;
 wire [L*8-1:0] sd;
 origin_banked_mem_v2 #(.BANKS(B),.DEPTH(D),.LANES(L)) dut(clk,reset,wv,wa,wd,wr,rv,rb,ra,rr,sv,sd);
 reg [7:0] refmem[0:B-1][0:D-1];
 reg [L-1:0] expected;
 reg [L*8-1:0] data;
 integer i,j,t,b,a,checks,shared,grants;
 integer seen[0:B-1];
 initial begin
 checks=0;shared=0;
 repeat(2) @(negedge clk);reset=0;
 for(i=0;i<D;i=i+1) begin
 wv='1;
 for(j=0;j<B;j=j+1) begin wa[j*AW+:AW]=i;wd[j*8+:8]=$random;refmem[j][i]=wd[j*8+:8];end
 @(negedge clk);
 end
 for(t=0;t<3000;t=t+1) begin
 wv=$random;rv=$random;
 for(j=0;j<B;j=j+1) begin wa[j*AW+:AW]=$unsigned($random)%D;wd[j*8+:8]=$random;seen[j]=-1;end
 for(i=0;i<L;i=i+1) begin
 rb[i*BW+:BW]=t%3==0?0:$unsigned($random)%B;
 ra[i*AW+:AW]=t%3==0?0:$unsigned($random)%D;
 end
 #1;expected=rr;data=0;grants=0;
 for(i=0;i<L;i=i+1) if(rr[i]) begin
 b=rb[i*BW+:BW];a=ra[i*AW+:AW];
 if(!rv[i]||b>=B||a>=D) $fatal(1,"invalid grant");
 if(wv[b]&&wa[b*AW+:AW]==a) $fatal(1,"collision");
 if(seen[b]!=-1&&seen[b]!=a) $fatal(1,"bank conflict");
 if(seen[b]==a) shared=shared+1;
 seen[b]=a;data[i*8+:8]=refmem[b][a];checks=checks+1;grants=grants+1;
 end
 for(i=0;i<L;i=i+1) if(rv[i]) begin
 b=rb[i*BW+:BW];a=ra[i*AW+:AW];
 if(seen[b]==a&&!rr[i]) $fatal(1,"missed broadcast");
 if(seen[b]==-1&&!(wv[b]&&wa[b*AW+:AW]==a)) $fatal(1,"missed bank grant");
 end
 for(j=0;j<B;j=j+1) if(wv[j]&&wr[j]) refmem[j][wa[j*AW+:AW]]=wd[j*8+:8];
 @(posedge clk);#1;
 if(sv!==expected||sd!==data) $fatal(1,"response mismatch");
 @(negedge clk);
 end
 wv=0;rv='1;rb=0;ra=0;#1;
 if(rr!={L{1'b1}}) $fatal(1,"broadcast");
 @(posedge clk);#1;if(sv!={L{1'b1}}) $fatal(1,"broadcast response");
 $display("BANKED PASS B=%0d D=%0d L=%0d reads=%0d shared=%0d",B,D,L,checks,shared);
 $finish;
 end
endmodule
