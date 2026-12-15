module origin_layout_v2_tb;
 parameter R=4,C=4,K=64,B=2;
 localparam RW=R>1?$clog2(R):1,CW=C>1?$clog2(C):1,KW=K>1?$clog2(K):1,BW=B>1?$clog2(B):1;
 localparam AW=$clog2((R+C)*K*B);
 reg [RW-1:0] row;reg [CW-1:0] col;reg [KW-1:0] k;reg [BW-1:0] bank;
 wire valid;wire [AW-1:0] a,b;
 origin_layout_v2 #(.ROWS(R),.COLS(C),.MAX_K(K),.BANKS(B)) dut(row,col,k,bank,valid,a,b);
 integer i,j,t,n,checks;
 initial begin
 checks=0;
 for(n=0;n<(1<<BW);n=n+1)
 for(i=0;i<(1<<RW);i=i+1)
 for(j=0;j<(1<<CW);j=j+1)
 for(t=0;t<(1<<KW);t=t+1) begin
 row=i;col=j;k=t;bank=n;#1;
 if(valid !== (i<R&&j<C&&t<K&&n<B)) $fatal(1,"valid mismatch");
 if(valid) begin
 if(a!==AW'(n*(R+C)*K+i*K+t)||b!==AW'(n*(R+C)*K+R*K+j*K+t)) $fatal(1,"address mismatch");
 if(a>=b||b>=(R+C)*K*B) $fatal(1,"bounds");
 end else if(a!==0||b!==0) $fatal(1,"invalid address");
 checks=checks+1;
 end
 $display("LAYOUT PASS R=%0d C=%0d K=%0d B=%0d checks=%0d",R,C,K,B,checks);
 $finish;
 end
endmodule
