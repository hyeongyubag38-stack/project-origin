`timescale 1ns/1ps
module origin_buffer_b1_tb;
reg clk=0;always #5 clk=~clk;
reg reset=0,configure=0,merged=0,bank=0,wr_en=0;
reg [1:0] mode;reg [6:0] k_len;
reg [9:0] wr_offset,rd_offset;
reg [7:0] wr_data;
wire [7:0] rd_data;wire error,configured;wire [10:0] size_bytes;
origin_buffer_b1 dut(clk,reset,configure,merged,bank,wr_en,mode,k_len,wr_offset,wr_data,rd_offset,rd_data,error,configured,size_bytes);
integer m,k,n,i,b;
task tick;begin @(posedge clk);#1;@(negedge clk);end endtask
task cfg(input integer md,kl,bk,mg);begin mode=md;k_len=kl;bank=bk;merged=mg;configure=1;tick;configure=0;end endtask
task put(input integer addr,val);begin wr_offset=addr;wr_data=val;wr_en=1;tick;wr_en=0;end endtask
task check(input integer addr,val);begin rd_offset=addr;#1;if(rd_data!== (val & 255)) $fatal(1,"read addr=%0d expected=%0d actual=%0d",addr,val&255,rd_data);end endtask
initial begin
@(negedge clk);reset=1;tick;reset=0;
put(0,1);if(!error) $fatal(1,"unconfigured write");
for(m=0;m<3;m=m+1) for(k=1;k<=64;k=k+1) begin
n=k*(m==0?16:8);
if(n<=512) begin
for(b=0;b<2;b=b+1) begin
cfg(m,k,b,0);if(error || size_bytes!=n) $fatal(1,"split config");
for(i=0;i<n;i=i+1) begin put(i,i+37*b+k);if(error) $fatal(1,"write");end
end
for(b=0;b<2;b=b+1) begin
cfg(m,k,b,0);
for(i=0;i<n;i=i+1) check(i,i+37*b+k);
put(n,99);if(!error) $fatal(1,"bounds");
end
end else begin
cfg(m,k,0,1);if(error || size_bytes!=n) $fatal(1,"merged config");
for(i=0;i<n;i=i+1) put(i,i/512*91+i+k);
for(i=0;i<n;i=i+1) check(i,i/512*91+i+k);
if(n<1024) begin put(n,99);if(!error) $fatal(1,"merged bounds");end
end
end
cfg(0,64,0,0);if(!error) $fatal(1,"oversize split");
cfg(2,64,0,1);if(!error) $fatal(1,"unneeded merge");
cfg(0,64,1,1);if(!error) $fatal(1,"merged bank");
cfg(3,1,0,0);if(!error) $fatal(1,"invalid mode");
cfg(2,0,0,0);if(!error) $fatal(1,"zero K");
cfg(2,65,0,0);if(!error) $fatal(1,"invalid K");
$display("192 MODE/K CONFIGURATIONS: PASS");
$display("BANK ISOLATION / MERGED ADDRESS / BOUNDS: PASS");
$display("INVALID CONFIGURATION: PASS");
$display("ALL BUFFER B1 TESTS PASSED");$finish;
end
endmodule
