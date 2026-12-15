module origin_rcs_index_tb;
 parameter D=16; localparam A=$clog2(D); localparam P=4;
 reg clk=0;always #1000 clk=~clk;
 reg reset=1;reg [P-1:0] v=0,s=0;
 reg [P*A-1:0] slot=0;reg [P*8-1:0] key=0;
 reg [7:0] qa=0,qb=0;
 wire [D-1:0] m0,m1;
 reg [D-1:0] refrow[0:255];
 integer i,j,k,t;
 origin_rcs_index #(D,A,P,0) a(clk,reset,v,s,slot,key,qa,qb,m0);
 origin_rcs_index #(D,A,P,1) b(clk,reset,v,s,slot,key,qa,qb,m1);
 initial begin
 for(i=0;i<256;i=i+1)refrow[i]=0;
 repeat(2) @(negedge clk);reset=0;
 for(t=0;t<2000;t=t+1)begin
 v=$random;s=$random;
 for(j=0;j<P;j=j+1)begin
 slot[j*A+:A]=$urandom_range(0,D-1);
 key[j*8+:8]=(t%3==0)?8'd3:$urandom_range(0,255);
 if(t%7==0)slot[j*A+:A]=0;
 if(v[j])refrow[key[j*8+:8]][slot[j*A+:A]]=s[j];
 end
 @(posedge clk);#1;
 for(k=0;k<256;k=k+1)begin
 qa=k;qb=(k+17)%256;#1;
 if(m0!==(refrow[qa]|refrow[qb])||m1!==m0)$fatal(1,"Mismatch D=%0d t=%0d key=%0d",D,t,k);
 end
 @(negedge clk);
 end
 $display("RCS index PASS depth=%0d",D);$finish;
 end
endmodule
