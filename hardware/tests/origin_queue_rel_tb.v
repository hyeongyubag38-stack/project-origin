module origin_queue_rel_tb;
 parameter D=16,I=12;localparam A=$clog2(D);
 reg clk=0;always #5 clk=~clk;
 reg reset=1;reg [I-1:0] iv=0;reg [I*32-1:0] id=0;reg [D-1:0] retire=0;
 wire [I-1:0] r0,r1;wire [I*A-1:0] a0,a1;
 wire [D-1:0] v0,v1,retired;wire [D*32-1:0] d0,d1;
 wire [D*A-1:0] ord;wire [A:0] count;wire [D*D-1:0] older;
 origin_queue_prefix #(.DEPTH(D),.IN(I)) refq(clk,reset,iv,id,r0,a0,retire,retired,v0,d0,ord,count);
 origin_queue_rel_v1 #(.DEPTH(D),.IN(I)) dut(clk,reset,iv,id,r1,a1,retire,v1,d1,older);
 integer t,i,j,k,n;reg [D*D-1:0] expected;
 initial begin n=0;repeat(2) @(negedge clk);reset=0;
 for(t=0;t<3000;t=t+1) begin
 iv=$random;for(i=0;i<I;i=i+1) id[i*32+:32]=$random;
 for(i=0;i<D;i=i+1) retire[i]=($unsigned($random)%4==0);
 #1;if(r0!==r1||a0!==a1) $fatal(1,"allocation");
 for(i=0;i<I;i=i+1) if(iv[i]&&r1[i]) n=n+1;
 @(posedge clk);#1;
 if(v0!==v1||d0!==d1) $fatal(1,"slots");
 expected=0;
 for(i=0;i<count;i=i+1) for(j=i+1;j<count;j=j+1)
 expected[ord[i*A+:A]*D+ord[j*A+:A]]=1;
 if(older!==expected) $fatal(1,"age t=%0d",t);
 @(negedge clk);
 end
 $display("REL PASS depth=%0d accepted=%0d",D,n);$finish;end
endmodule
