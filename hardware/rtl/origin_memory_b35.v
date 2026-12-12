module origin_memory_b35(
input wire clk,reset,
input wire cmd_valid,input wire [6:0] k_len,output wire cmd_ready,
input wire data_valid,input wire [63:0] data_in,output wire data_ready,
input wire split,
output wire result_valid,input wire result_ready,output wire [127:0] result);
reg [4095:0] bank[0:1];
reg [1:0] status[0:1];
reg [6:0] ks[0:1];
reg head,tail,loading,lb;
reg [5:0] offset;
wire busy;
wire launch=!busy && status[head]==2;
assign cmd_ready=!loading && status[tail]==0 && k_len>0 && k_len<=64;
assign data_ready=loading;
origin_split_b34 core(clk,reset,launch,split,ks[head],bank[head][2047:0],busy,result_valid,result_ready,result);
always @(posedge clk) begin
if(reset) begin
status[0]<=0;status[1]<=0;head<=0;tail<=0;loading<=0;lb<=0;offset<=0;
end else begin
if(cmd_valid && cmd_ready) begin
status[tail]<=1;ks[tail]<=k_len;lb<=tail;tail<=!tail;loading<=1;offset<=0;
end
if(data_valid && data_ready) begin
bank[lb][64*offset+:64]<=data_in;
if(offset==31) begin status[lb]<=2;loading<=0;end
else offset<=offset+1;
end
if(launch) begin status[head]<=0;head<=!head;end
end
end
endmodule
