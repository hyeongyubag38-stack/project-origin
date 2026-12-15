module origin_banked_mem_v2b_tb;
 localparam B=3,D=31,L=5,AW=5,BW=2;
 reg clk=0;always #5 clk=~clk;
 reg reset=1;
 reg [B-1:0] wv=0;reg [B*AW-1:0] wa=0;reg [B*8-1:0] wd=0;wire [B-1:0] wr;
 reg [L-1:0] rv=0,ready=0;reg [L*BW-1:0] rb=0;reg [L*AW-1:0] ra=0;
 wire [L-1:0] rr,sv,err;wire [L*8-1:0] sd;
 origin_banked_mem_v2b #(.BANKS(B),.DEPTH(D),.LANES(L)) dut(clk,reset,wv,wa,wd,wr,rv,rb,ra,rr,ready,sv,err,sd);
 integer i,t;integer count[0:L-1];reg [L-1:0] held;reg [L*8-1:0] saved;
 initial begin
 repeat(2) @(negedge clk);reset=0;
 for(i=0;i<D;i=i+1) begin wv='1;wa={3{5'(i)}};wd={3{8'(i+10)}};@(negedge clk);end
 wv=0;rv='1;ready='1;
 for(i=0;i<L;i=i+1) begin ra[i*AW+:AW]=i;count[i]=0;end
 for(t=0;t<500;t=t+1) begin
 #1;for(i=0;i<L;i=i+1) if(rr[i]) count[i]=count[i]+1;
 @(posedge clk);#1;
 for(i=0;i<L;i=i+1) if(sv[i]&&(err[i]||sd[i*8+:8]!=i+10)) $fatal(1,"fairness data");
 @(negedge clk);
 end
 for(i=0;i<L;i=i+1) if(count[i]!=100) $fatal(1,"fairness count");
 rv=0;ready='1;@(posedge clk);#1;
 if(sv!=0) $fatal(1,"drain before broadcast");
 @(negedge clk);rv='1;ra=0;ready=0;@(posedge clk);#1;
 if(sv!='1||err!=0) $fatal(1,"broadcast");
 saved=sd;held=sv;
 @(negedge clk);ra='1;rb='1;
 repeat(30) begin #1;if(rr!=0) $fatal(1,"accepted while blocked");@(posedge clk);#1;if(sv!==held||sd!==saved) $fatal(1,"hold");@(negedge clk);end
 ready=5'b00101;@(posedge clk);#1;if(sv!==5'b11010) $fatal(1,"partial consume");
 @(negedge clk);ready='1;@(posedge clk);#1;if(sv!='1||err!='1||sd!=0) $fatal(1,"invalid response");
 @(negedge clk);rv=0;ready=0;reset=1;@(posedge clk);#1;if(sv!=0||err!=0) $fatal(1,"reset flush");
 @(negedge clk);reset=0;ready='1;rv=1;rb=0;ra=0;@(posedge clk);#1;if(sv!=1||sd[7:0]!=10) $fatal(1,"memory preserved");
 @(negedge clk);wv=1;wa=31;#1;if(wr[0]) $fatal(1,"invalid write");
 $display("BANKED V2B PASS fairness=500 hold=30 partial/error/reset");$finish;
 end
endmodule
