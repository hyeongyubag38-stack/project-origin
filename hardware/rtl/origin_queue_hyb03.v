// Independent adaptation of lower-bit OR priority idea from Vortex VX_rr_arbiter.sv (Apache-2.0).
// https://github.com/vortexgpgpu/vortex/blob/master/hw/rtl/libs/VX_rr_arbiter.sv
module origin_queue_hyb03 #(parameter DEPTH=16, AW=$clog2(DEPTH), IN=12, PW=(IN>1?$clog2(IN):1))(
 input wire clk,reset,
 input wire [IN-1:0] in_valid,
 input wire [IN*32-1:0] in_data,
 output reg [IN-1:0] in_ready,
 output reg [IN*AW-1:0] alloc_slot,
 input wire [DEPTH-1:0] retire,
 output reg [DEPTH-1:0] retired,
 output reg [DEPTH-1:0] valid,
 output reg [DEPTH*32-1:0] data,
 output reg [DEPTH*AW-1:0] order,
 output reg [AW:0] count
);

 reg [PW-1:0] cursor,next_cursor;
 reg [DEPTH-1:0] nv;
 reg [DEPTH*32-1:0] nd;
 reg [DEPTH*AW-1:0] no;
 reg [AW:0] nc;
 reg [DEPTH-1:0] free_mask, grant;
 reg [IN-1:0] accepted;
 reg [AW-1:0] chosen[0:IN-1];
 reg [PW-1:0] port_id[0:IN-1];
 integer i,j,k,p;
 always @* begin
 retired=0;in_ready=0;alloc_slot=0;nv=valid;nd=data;
 next_cursor=cursor;accepted=0;free_mask=0;grant=0;p=0;
 for(j=0;j<IN;j=j+1) begin chosen[j]=0;port_id[j]=0;end
 if(!reset) begin
 retired=retire & valid; nv=valid & ~retired;free_mask=~nv;
 for(j=0;j<IN;j=j+1) begin
 p=cursor+j;if(p>=IN)p=p-IN;port_id[j]=p;
 grant=0;
 for(i=0;i<DEPTH;i=i+1) grant[i]=free_mask[i] && !(|(free_mask & (({DEPTH{1'b1}}) >> (DEPTH-i))));
 for(i=0;i<DEPTH;i=i+1) if(grant[i]) chosen[j]=i;
 if(|grant) begin
 in_ready[p]=1;alloc_slot[p*AW+:AW]=chosen[j];
 if(in_valid[p]) begin
 accepted[j]=1;free_mask=free_mask & ~grant;nv=nv|grant;
 for(i=0;i<DEPTH;i=i+1) if(grant[i]) nd[i*32+:32]=in_data[p*32+:32];
 next_cursor=(p==IN-1)?0:p+1;
 end end end end
 end

 reg [AW:0] prefix[0:DEPTH];
 reg [AW:0] ap[0:IN];
 reg [DEPTH-1:0] keep;
 integer x,y;
 always @* begin
 no=0;keep=0;prefix[0]=0;ap[0]=0;
 for(x=0;x<DEPTH;x=x+1) begin
 keep[x]=(x<count)&&!retired[order[x*AW+:AW]]&&!reset;
 prefix[x+1]=prefix[x]+keep[x];
 end
 for(x=0;x<IN;x=x+1) ap[x+1]=ap[x]+accepted[x];
 for(y=0;y<DEPTH;y=y+1) begin
 for(x=0;x<DEPTH;x=x+1) if(keep[x]&&prefix[x]==y) no[y*AW+:AW]=order[x*AW+:AW];
 for(x=0;x<IN;x=x+1) if(accepted[x]&&prefix[DEPTH]+ap[x]==y) no[y*AW+:AW]=chosen[x];
 end
 nc=prefix[DEPTH]+ap[IN];
 end
 always @(posedge clk) if(reset) begin valid<=0;data<=0;order<=0;count<=0;cursor<=0;end
 else begin valid<=nv;data<=nd;order<=no;count<=nc;cursor<=next_cursor;end
endmodule
