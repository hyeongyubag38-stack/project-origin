module origin_benchmark_v1_tb;
reg clk=0;always #5 clk=~clk;
reg reset=1,mode_request=0,mode_valid=0,cmd_valid=0,auto_enable=0,data_valid=0;
reg [3:0] requested_mask=15,result_ready=15;
reg [6:0] k_len=1;
reg [4:0] bandwidth=4;
reg [63:0] data_in=0;
wire mode_ready,adaptive_mode,cmd_ready,data_ready,idle,split_fire;
wire [1:0] cmd_tile;
wire [3:0] result_valid;
wire [511:0] result;
origin_top_v1 dut(clk,reset,mode_request,mode_valid,mode_ready,adaptive_mode,cmd_valid,auto_enable,requested_mask,k_len,bandwidth,cmd_ready,cmd_tile,data_valid,data_in,data_ready,result_valid,result_ready,result,idle,split_fire);
localparam N=24;
integer arch,profile,bw,q,i,j,p,w,x,y,dim,physical_dim,slot,desired,arrival;
integer cycle,received,latency,maxlat,reads,hostbytes,splits,overlap,useful,issued,head,tail;
integer arrivals[0:N-1],dims[0:N-1],lengths[0:N-1];
integer fifo[0:N-1],tilejob[0:3];
reg [511:0] expected[0:N-1];
reg [7:0] bytes[0:511];
integer z,id,lat;
always @(posedge clk) if(!reset) begin
cycle=cycle+1;
if(split_fire) splits=splits+1;
if(data_valid&&data_ready) begin
hostbytes=hostbytes+8;
if(dut.computing||dut.grant!=0) overlap=overlap+1;
end
if(adaptive_mode) reads=reads+$countones(dut.sav)+$countones(dut.sbv);
else if(dut.matrix.state==2) reads=reads+dut.matrix.n;
for(z=0;z<4;z=z+1) if(result_valid[z]&&result_ready[z]) begin
if(adaptive_mode) begin
id=tilejob[z];
if(id<0||result[128*z+:128]!==expected[id][127:0]) $fatal(1,"adaptive result");
tilejob[z]=-1;
end else begin
if(head>=tail) $fatal(1,"unexpected result");
id=fifo[head];head=head+1;
if(result!==expected[id]) $fatal(1,"matrix result");
end
lat=cycle-arrivals[id];latency=latency+lat;if(lat>maxlat) maxlat=lat;
received=received+1;
end
end
function integer operand(input integer job,lane,k,side);
begin operand=((job*19+lane*31+k*7+side*43)%255)-127;end
endfunction
task run_case;
begin
reset=1;cmd_valid=0;data_valid=0;mode_valid=0;
repeat(2) @(negedge clk);
cycle=0;received=0;latency=0;maxlat=0;reads=0;hostbytes=0;splits=0;overlap=0;useful=0;issued=0;head=0;tail=0;
for(i=0;i<4;i=i+1) tilejob[i]=-1;
bandwidth=bw;auto_enable=arch==3;
for(q=0;q<N;q=q+1) begin
dims[q]=profile==0?4:profile==3?(q%3==0?4:2):2;
lengths[q]=profile==0?64:1+(q*17+29)%64;
arrivals[q]=profile==2?q*100:profile==3?q*20:0;
useful=useful+dims[q]*dims[q]*lengths[q];
end
reset=0;
for(q=0;q<N;q=q+1) begin
while(cycle<arrivals[q]) @(negedge clk);
dim=dims[q];k_len=lengths[q];
// A: fixed integrated, B: independent, C: static shape policy, D: adaptive.
desired=(arch==1||arch==3)&&dim==2;
if(adaptive_mode!=desired) begin
mode_request=desired;mode_valid=1;#1;
while(!mode_ready) begin @(negedge clk);#1;end
@(negedge clk);mode_valid=0;
end
physical_dim=desired?2:4;
requested_mask=arch==1?0:arch==2?(bw==16?0:bw==8?3:15):15;
expected[q]=0;
for(i=0;i<physical_dim;i=i+1) for(p=0;p<64;p=p+1) begin
bytes[64*i+p]=(i<dim&&p<k_len)?operand(q,i,p,0):0;
bytes[64*physical_dim+64*i+p]=(i<dim&&p<k_len)?operand(q,i,p,1):0;
end
for(i=0;i<physical_dim;i=i+1) for(j=0;j<physical_dim;j=j+1) for(p=0;p<k_len;p=p+1) begin
x=$signed(bytes[64*i+p]);y=$signed(bytes[64*physical_dim+64*j+p]);
expected[q][32*(physical_dim*i+j)+:32]=expected[q][32*(physical_dim*i+j)+:32]+x*y;
end
cmd_valid=1;#1;while(!cmd_ready) begin @(negedge clk);#1;end
if(desired) begin slot=cmd_tile;if(tilejob[slot]!=-1) $fatal(1,"slot busy");tilejob[slot]=q;end
else begin fifo[tail]=q;tail=tail+1;end
issued=issued+1;
@(negedge clk);cmd_valid=0;
for(w=0;w<physical_dim*16;w=w+1) begin
for(i=0;i<8;i=i+1) data_in[8*i+:8]=bytes[8*w+i];
data_valid=1;#1;if(!data_ready) $fatal(1,"data ready");
@(negedge clk);
end
data_valid=0;
end
while(!idle||received<N) @(negedge clk);
if(received!=N||issued!=N) $fatal(1,"job count");
$display("BENCH P=%0d BW=%0d ARCH=%0d CYCLES=%0d AVG_LAT=%0.2f MAX_LAT=%0d UTIL=%0.2f READS=%0d HOST=%0d SPLITS=%0d OVERLAP=%0d",profile,bw,arch,cycle,1.0*latency/N,maxlat,100.0*useful/(16.0*cycle),reads,hostbytes,splits,overlap);
end
endtask
initial begin
@(negedge clk);
for(profile=0;profile<4;profile=profile+1)
for(bw=4;bw<=16;bw=bw*2)
for(arch=0;arch<4;arch=arch+1) run_case;
$display("48 CONFIGURATIONS / 1152 JOBS / EXACT MATRIX RESULTS: PASS");
$display("ALL RTL ARCHITECTURE BENCHMARKS PASSED");$finish;
end
initial begin #20000000;$fatal(1,"timeout");end
endmodule
