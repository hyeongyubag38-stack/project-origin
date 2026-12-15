module origin_scheduler_distributed_tb;
reg clk=0;always #5 clk=~clk;
reg reset=1,fast_enable=1,issue_ready=0;
reg [11:0] in_valid=0;reg [383:0] in_data=0;
wire [11:0] in_ready;wire issue_valid,idle;
wire [9:0] task_valid;wire [319:0] tasks;wire [127:0] operands;wire [3:0] packed_mode;
origin_scheduler_distributed #(.LOCAL_DEPTH(8)) dut(.*);
reg [31:0] expected[0:65535];reg live[0:65535];
integer i,j,t,tag=0,adds=0,outs=0,aligned=0,dynamic_count=0;
reg [11:0] accepted;reg [31:0] word;
reg signed [7:0] a,b,x,y,z;reg signed [15:0] p,q;
reg held=0;reg [461:0] packet;
initial begin
for(i=0;i<65536;i=i+1)live[i]=0;
repeat(2)@(negedge clk);reset=0;
for(i=0;i<10000;i=i+1)begin
 if(in_valid==0&&i<9000)begin
 in_valid=(i%2==0)?12'h3ff:($random&12'hfff);
 for(j=0;j<12;j=j+1)begin
 in_data[j*32+:32]={tag[15:0],16'($random)};tag=tag+1;
 end
 if(i%2==0)for(j=0;j<5;j=j+1)in_data[64*j+40+:8]=in_data[64*j+8+:8];
 end
 issue_ready=i>=9000||($random&3)!=0;
 #1;
 if(held&&(!issue_valid||packet!=={task_valid,tasks,operands,packed_mode}))$fatal(1,"stall");
 held=issue_valid&&!issue_ready;packet={task_valid,tasks,operands,packed_mode};
 accepted=in_valid&in_ready;
 for(j=0;j<12;j=j+1)if(accepted[j])begin
 word=in_data[j*32+:32];t=word[31:16];if(live[t])$fatal(1,"tag reuse");
 live[t]=1;expected[t]=word;adds=adds+1;
 if(j<6)aligned=aligned+1;else dynamic_count=dynamic_count+1;
 end
 if(issue_valid&&issue_ready)for(j=0;j<10;j=j+1)if(task_valid[j])begin
 word=tasks[j*32+:32];t=word[31:16];
 if(!live[t]||expected[t]!==word)$fatal(1,"lost or duplicate task");
 live[t]=0;outs=outs+1;a=word[15:8];b=word[7:0];p=a*b;
 if(j<8)begin x=operands[24*(j/2)+:8];y=operands[24*(j/2)+8+:8];z=operands[24*(j/2)+16+:8];q=x*((j%2)?z:y);if(j%2&&!packed_mode[j/2])$fatal(1,"packed");end
 else begin x=operands[96+16*(j-8)+:8];y=operands[104+16*(j-8)+:8];q=x*y;end
 if(p!==q)$fatal(1,"operand mismatch");
 end
 @(posedge clk);@(negedge clk);in_valid=in_valid&~accepted;
end
if(!idle||in_valid!=0||adds!=outs||aligned==0||dynamic_count==0)$fatal(1,"drain");
$display("HYB distributed PASS adds=%0d outs=%0d bank0=%0d bank1=%0d",adds,outs,aligned,dynamic_count);$finish;
end
endmodule
