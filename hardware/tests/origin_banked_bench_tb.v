// Fixed per-lane request streams; hold until accepted. Same sink schedule for both DUTs.
module origin_banked_bench_tb;
 parameter B=4,L=8,D=256,N=256,PROFILE=0,STALL=0,SEED=1,VERSION=0;
 localparam BW=$clog2(B),AW=$clog2(D);
 reg clk=0;always #5 clk=~clk;
 reg reset=1;
 reg [B-1:0] wv=0;reg [B*AW-1:0] wa=0;reg [B*8-1:0] wd=0;wire [B-1:0] wr;
 reg [L-1:0] rv=0,ready=0;reg [L*BW-1:0] rb=0;reg [L*AW-1:0] ra=0;
 wire [L-1:0] rr,sv,err;wire [L*8-1:0] sd;
 wire [B-1:0] fire;
 generate if(VERSION==0) begin:g0
 origin_banked_mem_v2b #(.BANKS(B),.DEPTH(D),.LANES(L)) dut(clk,reset,wv,wa,wd,wr,rv,rb,ra,rr,ready,sv,err,sd);
 assign fire=dut.read_en;
 end else begin:g1
 origin_banked_mem_v2c #(.BANKS(B),.DEPTH(D),.LANES(L)) dut(clk,reset,wv,wa,wd,wr,rv,rb,ra,rr,ready,sv,err,sd,,fire,);
 end endgenerate
 function automatic [31:0] hash(input integer lane,idx,salt);
 reg [31:0] x;
 begin x=(lane+1)*32'h9e3779b9 ^ (idx+1)*32'h85ebca6b ^ salt*32'hc2b2ae35 ^ SEED;
 x=x^(x>>16);x=x*32'h7feb352d;x=x^(x>>15);hash=x;end
 endfunction
 function automatic integer bank(input integer lane,idx);
 begin case(PROFILE)
 0:bank=lane%B;
 1:bank=hash(lane,idx,1)%B;
 2:bank=0;
 default:bank=(lane/2)%B;
 endcase end endfunction
 function automatic integer addr(input integer lane,idx);
 begin addr=PROFILE==3?idx%D:hash(lane,idx,2)%D;end endfunction
 function automatic [7:0] value(input integer b,a);
 begin value=(b*37+a*13+SEED)%256;end endfunction
 integer sent[0:L-1],got[0:L-1],born[0:L-1][0:N-1];
 integer i,j,t,total,reads,lat,maxlat,delay,issue_lat,issue_max,reqstart[0:L-1];
 integer first[0:L-1];
 initial begin
 total=0;reads=0;lat=0;maxlat=0;issue_lat=0;issue_max=0;
 for(i=0;i<L;i=i+1) begin sent[i]=0;got[i]=0;reqstart[i]=0;first[i]=0;end
 repeat(2) @(negedge clk);reset=0;
 for(i=0;i<D;i=i+1) begin
 wv='1;for(j=0;j<B;j=j+1) begin wa[j*AW+:AW]=i;wd[j*8+:8]=value(j,i);end
 @(negedge clk);end
 wv=0;
 for(t=0;total<L*N;t=t+1) begin
 if(t>1000000) $fatal(1,"timeout");
 for(i=0;i<L;i=i+1) begin
 rv[i]=sent[i]<N;
 rb[i*BW+:BW]=bank(i,sent[i]);ra[i*AW+:AW]=addr(i,sent[i]);
 ready[i]=1;
 if(STALL==1&&i==0&&t%64<32) ready[i]=0;
 if(STALL==2&&hash(i,t,3)%100<30) ready[i]=0;
 if(STALL==3&&t%64<32) ready[i]=0;
 end
 #1;
 for(j=0;j<B;j=j+1) if(fire[j]) reads=reads+1;
 for(i=0;i<L;i=i+1) begin
 if(sv[i]&&ready[i]) begin
 if(got[i]>=sent[i]||err[i]||sd[i*8+:8]!==value(bank(i,got[i]),addr(i,got[i]))) $fatal(1,"response mismatch");
 delay=t-born[i][got[i]];lat=lat+delay;if(delay>maxlat) maxlat=delay;
 delay=t-got[i];issue_lat=issue_lat+delay;if(delay>issue_max) issue_max=delay;
 got[i]=got[i]+1;total=total+1;
 end
 if(rv[i]&&rr[i]) begin born[i][sent[i]]=t;sent[i]=sent[i]+1;end
 end
 @(negedge clk);
 end
 for(i=0;i<L;i=i+1) if(sent[i]!=N||got[i]!=N) $fatal(1,"count");
 $display("BENCH version=%0d banks=%0d lanes=%0d profile=%0d stall=%0d seed=%0d requests=%0d cycles=%0d reads=%0d response_latency_sum=%0d response_max=%0d release_latency_sum=%0d release_max=%0d",VERSION,B,L,PROFILE,STALL,SEED,total,t,reads,lat,maxlat,issue_lat,issue_max);
 $finish;
 end
endmodule
