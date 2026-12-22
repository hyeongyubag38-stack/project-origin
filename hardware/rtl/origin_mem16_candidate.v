// Experimental standalone 1KiB byte-addressed bank fabric; NOT connected to origin_top_v1.
// Synchronous response, producer holds each unaccepted lane valid/address/data.
// Read/write semantics: same-address accepted write wins. After MAX_CONFLICT_WRITES
// consecutive accepted conflicts, defer the selected write until a read can progress.
// Fairness is conditional on consumer readiness, stable requests and reset deasserted.
module origin_mem16_candidate #(
 parameter XOR_LAYOUT=1,
 parameter MAX_CONFLICT_WRITES=8
)(
 input clk,reset,
 input [7:0] wr_valid,
 input [79:0] wr_addr,
 input [63:0] wr_data,
 output reg [7:0] wr_ready,
 input [15:0] rd_valid,
 input [159:0] rd_addr,
 output wire [15:0] rd_ready,
 input [15:0] rsp_ready,
 output wire [15:0] rsp_valid,rsp_error,
 output wire [127:0] rsp_data
);
 function [3:0] bank_of(input [9:0] a);
   bank_of=a[9:6] ^ (XOR_LAYOUT ? {a[0],a[1],1'b0,a[2]} : 4'b0);
 endfunction
 wire [15:0] bank_wvalid, bank_wready, bank_blocked, bank_fire, lane_available;
 wire [95:0] bank_waddr,bank_raddr;
 wire [127:0] bank_wdata;
 wire [63:0] bank_rselect;
 wire [15:0] selected_valid;
 wire [47:0] selected_lane;
 genvar r,b;
 generate for(r=0;r<16;r=r+1) begin: map_read
   assign bank_rselect[4*r+:4]=bank_of(rd_addr[10*r+:10]);
   assign bank_raddr[6*r+:6]=rd_addr[10*r+:6];
 end
 for(b=0;b<16;b=b+1) begin: map_write
   localparam CW=(MAX_CONFLICT_WRITES>1?$clog2(MAX_CONFLICT_WRITES+1):1);
   reg [CW-1:0] conflicts;
   reg [2:0] cursor,chosen;
   reg found,collision;
   reg [9:0] address;
   reg [7:0] payload;
   integer i,p,j;
   reg conflict_read_granted;
   integer q;
   always @* begin
     conflict_read_granted=0;
     for(q=0;q<16;q=q+1)
       if(rd_valid[q] && rd_ready[q] && rd_addr[10*q+:10]==address) conflict_read_granted=1;
   end
   always @* begin
     found=0;chosen=0;address=0;payload=0;p=0;
     for(i=0;i<8;i=i+1) begin
       p=(cursor+i)%8;
       if(!found && wr_valid[p] && bank_of(wr_addr[10*p+:10])==b) begin
         found=1;chosen=p[2:0];address=wr_addr[10*p+:10];payload=wr_data[8*p+:8];
       end
     end
     collision=0;
     for(j=0;j<16;j=j+1)
       if(found && rd_valid[j] && lane_available[j] && rd_addr[10*j+:10]==address)
         collision=1;
   end
   wire defer_write=(MAX_CONFLICT_WRITES>0) && collision &&
                    (conflicts>=MAX_CONFLICT_WRITES) && !bank_blocked[b];
   assign bank_wvalid[b]=!reset && found && !defer_write;
   assign bank_waddr[6*b+:6]=address[5:0];
   assign bank_wdata[8*b+:8]=payload;
   assign selected_valid[b]=bank_wvalid[b] && bank_wready[b];
   assign selected_lane[3*b+:3]=chosen;
   always @(posedge clk) begin
     if(reset) begin cursor<=0;conflicts<=0;end
     else begin
       if(selected_valid[b]) cursor<=chosen+3'd1;
       if(!collision || conflict_read_granted) conflicts<=0;
       else if(defer_write) conflicts<=conflicts; // keep saturated until conflicting read is served
       else if(selected_valid[b] && conflicts<MAX_CONFLICT_WRITES) conflicts<=conflicts+1'b1;
     end
   end
 end endgenerate
 integer w;
 always @* begin
   wr_ready=0;
   for(w=0;w<16;w=w+1)
     if(selected_valid[w]) wr_ready[selected_lane[3*w+:3]]=1;
 end
 origin_banked_mem_v2c #(.BANKS(16),.DEPTH(64),.LANES(16),.DATA_W(8)) ram(
   .clk(clk),.reset(reset),.wr_valid(bank_wvalid),.wr_addr(bank_waddr),.wr_data(bank_wdata),.wr_ready(bank_wready),
   .rd_valid(rd_valid),.rd_bank(bank_rselect),.rd_addr(bank_raddr),.rd_ready(rd_ready),
   .rsp_ready(rsp_ready),.rsp_valid(rsp_valid),.rsp_error(rsp_error),.rsp_data(rsp_data),
   .bank_blocked(bank_blocked),.bank_read_fire(bank_fire),.lane_available(lane_available));
endmodule
