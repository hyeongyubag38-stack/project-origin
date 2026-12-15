module origin_hyb_aligned_tb;
reg clk=0; always #5 clk=~clk;
reg reset=1,ready=0; reg [11:0] v=0; reg [383:0] d=0;
wire [11:0] accept;wire issue,err;wire [9:0] lanes;wire [319:0] tasks;wire [127:0] ops;wire [3:0] modes;wire [4:0] count;
origin_hyb_aligned dut(clk,reset,1'b0,v,d,accept,ready,issue,lanes,tasks,ops,modes,count,err);
integer i,k,n,accepted=0,retired=0;reg [9:0] ev=0;reg [319:0] ed=0;reg advance,bad;
initial begin
for(i=0;i<20000;i=i+1) begin
 @(negedge clk);reset=(i==0);ready=$random;v=0;d=0;
 for(k=0;k<5;k=k+1) begin
 v[2*k+:2]=($random&1)?3:0;
 d[64*k+:64]={$random,$random};d[64*k+40+:8]=d[64*k+8+:8];
 end
 if(i%97==1) v[10]=1;
 if(i%101==1) v[1:0]=1;
 if(i%103==1) begin v[1:0]=3;d[40+:8]=~d[8+:8];end
 #1;
 bad=v[10]||v[11];for(k=0;k<5;k=k+1) bad=bad||(v[2*k]!=v[2*k+1])||(v[2*k]&&d[64*k+8+:8]!=d[64*k+40+:8]);
 advance=ready||ev==0;
 if(err!==(!reset&&bad)||accept!=={2'b0,{10{advance&&!reset&&!bad}}}) $fatal(1,"input contract");
 if(!reset) begin
 if(lanes!==ev||tasks!==ed||issue!==(ev!=0)) $fatal(1,"packet");
 n=0;for(k=0;k<10;k=k+1)n=n+ev[k];if(count!==n[4:0])$fatal(1,"count");
 for(k=0;k<4;k=k+1) if(modes[k]!==ev[2*k+1]||ops[24*k+:24]!=={ed[64*k+32+:8],ed[64*k+:8],ed[64*k+8+:8]})$fatal(1,"pack");
 for(k=0;k<2;k=k+1)if(ops[96+16*k+:16]!=={ed[256+32*k+:8],ed[264+32*k+:8]})$fatal(1,"single");
 if(ready)retired=retired+n;
 end
 if(reset)begin ev=0;ed=0;end
 else if(advance)begin ev=bad?0:v[9:0];ed=bad?0:d[319:0];for(k=0;k<10;k=k+1)accepted=accepted+ev[k];end
end
@(negedge clk);ready=1;v=0;#1;for(k=0;k<10;k=k+1)retired=retired+lanes[k];
if(accepted!=retired)$fatal(1,"conservation");
$display("HYB aligned PASS accepted=%0d retired=%0d",accepted,retired);$finish;
end
endmodule
