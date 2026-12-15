// R03.2a: synchronous banked memory, read coalescing, per-bank arbitration.
// One write and one read per bank per cycle; same-address write stalls read.
module origin_banked_mem_v2c #(
 parameter BANKS=4, DEPTH=256, LANES=8, DATA_W=8,
 parameter BW=(BANKS>1?$clog2(BANKS):1),
 parameter AW=(DEPTH>1?$clog2(DEPTH):1),
 parameter LW=(LANES>1?$clog2(LANES):1)
)(
 input clk,reset,
 input [BANKS-1:0] wr_valid,
 input [BANKS*AW-1:0] wr_addr,
 input [BANKS*DATA_W-1:0] wr_data,
 output wire [BANKS-1:0] wr_ready,
 input [LANES-1:0] rd_valid,
 input [LANES*BW-1:0] rd_bank,
 input [LANES*AW-1:0] rd_addr,
 output reg [LANES-1:0] rd_ready,
 input [LANES-1:0] rsp_ready,
 output reg [LANES-1:0] rsp_valid,
 output reg [LANES-1:0] rsp_error,
 output reg [LANES*DATA_W-1:0] rsp_data,
 output wire [BANKS-1:0] bank_blocked,bank_read_fire,
 output wire [LANES-1:0] lane_available
);
 wire [BANKS*DATA_W-1:0] bank_data;
 wire [BANKS-1:0] read_en;
 wire [BANKS*AW-1:0] read_addr;
 reg [LANES*BW-1:0] rsp_bank;
 assign lane_available=~(rsp_valid & ~rsp_ready) & {LANES{!reset}};
 assign bank_read_fire=read_en;
 wire [LANES-1:0] invalid;
 genvar v;
 generate for(v=0;v<LANES;v=v+1) begin: validation
 assign invalid[v]=rd_bank[v*BW+:BW]>=BANKS || rd_addr[v*AW+:AW]>=DEPTH;
 end endgenerate
 genvar b;
 generate for(b=0;b<BANKS;b=b+1) begin: banks
   reg [DATA_W-1:0] mem[0:DEPTH-1];
   reg [DATA_W-1:0] q;
   reg [LW-1:0] cursor;
   reg found,blocked;
   integer h;
   always @* begin
     blocked=0;
     for(h=0;h<LANES;h=h+1)
       if(rsp_valid[h]&&!rsp_ready[h]&&!rsp_error[h]&&rsp_bank[h*BW+:BW]==b) blocked=1;
   end
   assign bank_blocked[b]=blocked;
   reg [AW-1:0] addr;
   reg [LW-1:0] winner;
   integer i,p;
   assign wr_ready[b]=!reset && wr_addr[b*AW+:AW]<DEPTH;
   always @* begin
     found=0;addr=0;winner=0;p=0;
     for(i=0;i<LANES;i=i+1) begin
       p=(cursor+i)%LANES;
       if(!found && !reset && !blocked && lane_available[p] && rd_valid[p] && rd_bank[p*BW+:BW]==b &&
          rd_addr[p*AW+:AW]<DEPTH &&
          !(wr_valid[b]&&wr_ready[b]&&wr_addr[b*AW+:AW]==rd_addr[p*AW+:AW])) begin
         found=1;addr=rd_addr[p*AW+:AW];winner=p;
       end
     end
   end
   assign read_en[b]=found;
   assign read_addr[b*AW+:AW]=addr;
   assign bank_data[b*DATA_W+:DATA_W]=q;
   always @(posedge clk) begin
     if(wr_valid[b]&&wr_ready[b]) mem[wr_addr[b*AW+:AW]]<=wr_data[b*DATA_W+:DATA_W];
     if(found) q<=mem[addr];
     if(reset) cursor<=0;
     else if(found) cursor<=winner==LANES-1?0:winner+1'b1;
   end
 end endgenerate
 integer l;
 always @* begin
   rd_ready=0;
   for(l=0;l<LANES;l=l+1)
     if(!reset && lane_available[l] && rd_valid[l])
       if(invalid[l]) rd_ready[l]=1;
       else
       if(read_en[rd_bank[l*BW+:BW]] && rd_addr[l*AW+:AW]==read_addr[rd_bank[l*BW+:BW]*AW+:AW])
         rd_ready[l]=1;
 end
 always @(posedge clk) begin
   if(reset) begin rsp_valid<=0;rsp_bank<=0;rsp_error<=0;end
   else begin
     rsp_valid<=(rsp_valid & ~rsp_ready)|rd_ready;
     rsp_error<=(rsp_error & rsp_valid & ~rsp_ready)|(rd_ready & invalid);
     for(integer n=0;n<LANES;n=n+1)
       if(rd_ready[n]) rsp_bank[n*BW+:BW]<=rd_bank[n*BW+:BW];
   end
 end
 integer j;
 always @* begin
   rsp_data=0;
   for(j=0;j<LANES;j=j+1)
     if(rsp_valid[j] && !rsp_error[j]) rsp_data[j*DATA_W+:DATA_W]=bank_data[rsp_bank[j*BW+:BW]*DATA_W+:DATA_W];
 end
endmodule
