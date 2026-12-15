module origin_banked_mem_v2c_tb;
 parameter B=4,D=31,L=8;
 localparam BW=B>1?$clog2(B):1,AW=D>1?$clog2(D):1;
 reg clk=0;always #5 clk=~clk;
 reg reset=1;
 reg [B-1:0] wv=0;reg [B*AW-1:0] wa=0;reg [B*8-1:0] wd=0;wire [B-1:0] wr;
 reg [L-1:0] rv=0,ready=0;reg [L*BW-1:0] rb=0;reg [L*AW-1:0] ra=0;
 wire [L-1:0] rr,sv,err,avail;wire [L*8-1:0] sd;wire [B-1:0] blocked,fire;
 origin_banked_mem_v2c #(.BANKS(B),.DEPTH(D),.LANES(L)) dut(clk,reset,wv,wa,wd,wr,rv,rb,ra,rr,ready,sv,err,sd,blocked,fire,avail);
 reg [7:0] mem[0:B-1][0:D-1];
 reg [L-1:0] ev=0,ee=0;reg [L*8-1:0] ed=0;
 integer i,j,t,b,a,accepted,consumed,discarded;
 integer selected[0:B-1];
 initial begin
 accepted=0;consumed=0;discarded=0;
 repeat(2) @(negedge clk);reset=0;
 for(i=0;i<D;i=i+1) begin
 wv='1;for(j=0;j<B;j=j+1) begin wa[j*AW+:AW]=i;wd[j*8+:8]=i+j;mem[j][i]=i+j;end
 @(negedge clk);end
 wv=0;
 for(t=0;t<5000;t=t+1) begin
 ready=$random;rv=$random;wv=$random;
 if(t<100) begin ready='1;ready[0]=0;rv='1;wv=0;end
 for(j=0;j<B;j=j+1) begin wa[j*AW+:AW]=$unsigned($random)%D;wd[j*8+:8]=$random;selected[j]=-1;end
 for(i=0;i<L;i=i+1) begin
 rb[i*BW+:BW]=t<100?i%B:$random;
 ra[i*AW+:AW]=t<100?0:$random;
 end
 #1;
 if(t>0&&t<100&&B>1) begin
 if(!blocked[0]||fire[0]||!fire[1]) $fatal(1,"bank isolation");
 end
 for(i=0;i<L;i=i+1) begin
 if(ev[i]&&ready[i]) begin ev[i]=0;ee[i]=0;ed[i*8+:8]=0;consumed=consumed+1;end
 if(rr[i]) begin
 if(ev[i]||!rv[i]) $fatal(1,"overwrite");
 b=rb[i*BW+:BW];a=ra[i*AW+:AW];ev[i]=1;accepted=accepted+1;
 if(b>=B||a>=D) begin ee[i]=1;ed[i*8+:8]=0;end
 else begin
 if(blocked[b]||!fire[b]||(wv[b]&&wa[b*AW+:AW]==a)) $fatal(1,"illegal read");
 if(selected[b]!=-1&&selected[b]!=a) $fatal(1,"bank conflict");
 selected[b]=a;ee[i]=0;ed[i*8+:8]=mem[b][a];
 end end end
 for(j=0;j<B;j=j+1) if(wv[j]&&wr[j]) mem[j][wa[j*AW+:AW]]=wd[j*8+:8];
 @(posedge clk);#1;
 if(sv!==ev||err!==ee||sd!==ed) $fatal(1,"scoreboard t=%0d",t);
 @(negedge clk);
 end
 rv=0;wv=0;ready='1;for(i=0;i<L;i=i+1) if(ev[i]) consumed=consumed+1;
 @(posedge clk);#1;if(sv!=0||accepted!=consumed) $fatal(1,"drain");
 $display("V2C PASS B=%0d D=%0d L=%0d accepted=%0d consumed=%0d",B,D,L,accepted,consumed);$finish;
 end
endmodule
