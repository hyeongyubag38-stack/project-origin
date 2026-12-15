module origin_hyb_reduce_tb;
reg clk=0;always #5 clk=~clk;
reg reset=1,clear=0,issue_valid=0;reg [9:0] task_valid=0;
reg [319:0] tasks=0;reg [159:0] products=0;
wire [511:0] result;wire busy;
origin_hyb_reduce dut(.*);
reg [511:0] refsum=0,pending=0,expected=0;
reg [1:0] validpipe=0;
integer i,l,d,n=0;reg signed [15:0] p;
initial begin
for(i=0;i<10004;i=i+1)begin
 @(negedge clk);
 reset=i==0||i==5000;clear=i==2000||i==2001;
 issue_valid=i<10000&&(i%7!=0);
 task_valid=i<100?10'h3ff:$random;
 for(l=0;l<10;l=l+1)begin
 tasks[32*l+16+:4]=i<100?i%16:$random;
 products[16*l+:16]=i<100?(i%2?16'h4000:16'hc080):$random;
 end
 @(posedge clk);
 if(reset||clear)begin refsum=0;pending=0;expected=0;validpipe=0;end
 else begin
 expected=pending;pending=refsum;validpipe={validpipe[0],issue_valid&&(|task_valid)};
 for(l=0;l<10;l=l+1)if(issue_valid&&task_valid[l])begin
 d=tasks[32*l+16+:4];p=products[16*l+:16];
 refsum[32*d+:32]=$signed(refsum[32*d+:32])+p;n=n+1;
 end
 end
 #1;if(result!==expected||busy!==( |validpipe))$fatal(1,"cycle %0d",i);
end
if(result!==refsum||busy)$fatal(1,"drain");
$display("HYB reduce PASS products=%0d cycles=%0d",n,i);$finish;
end
endmodule
