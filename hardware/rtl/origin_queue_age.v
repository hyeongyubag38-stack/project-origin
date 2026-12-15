module origin_queue_age #(parameter DEPTH=16, AW=$clog2(DEPTH), IN=12, PW=(IN>1?$clog2(IN):1))(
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
 grant=free_mask & (~free_mask+1'b1);
 for(i=0;i<DEPTH;i=i+1) if(grant[i]) chosen[j]=i;
 if(|grant) begin
 in_ready[p]=1;alloc_slot[p*AW+:AW]=chosen[j];
 if(in_valid[p]) begin
 accepted[j]=1;free_mask=free_mask & ~grant;nv=nv|grant;
 for(i=0;i<DEPTH;i=i+1) if(grant[i]) nd[i*32+:32]=in_data[p*32+:32];
 next_cursor=(p==IN-1)?0:p+1;
 end end end end
 end

 // Relative age ranks, bounded by DEPTH, avoid timestamp wrap.
 reg [AW-1:0] age[0:DEPTH-1],next_age[0:DEPTH-1];
 integer x,y,z;
 reg [AW:0] rank, survivors;
 always @* begin
 survivors=0;no=0;rank=0;
 for(x=0;x<DEPTH;x=x+1) if(valid[x]&&!retired[x]&&!reset) survivors=survivors+1'b1;
 for(x=0;x<DEPTH;x=x+1) begin
 rank=0;next_age[x]=0;
 if(valid[x]&&!retired[x]&&!reset) begin
 for(y=0;y<DEPTH;y=y+1) if(valid[y]&&!retired[y]&&age[y]<age[x]) rank=rank+1'b1;
 next_age[x]=rank;
 end
 rank=survivors;
 for(z=0;z<IN;z=z+1) if(accepted[z]) begin
 if(chosen[z]==x) next_age[x]=rank;
 rank=rank+1'b1;
 end
 end
 nc=rank;
 for(y=0;y<DEPTH;y=y+1)
 for(x=0;x<DEPTH;x=x+1) if(valid[x]&&age[x]==y) no[y*AW+:AW]=x;
 end
 integer g;
 always @(posedge clk) if(reset) begin valid<=0;data<=0;count<=0;cursor<=0;for(g=0;g<DEPTH;g=g+1)age[g]<=0;end
 else begin valid<=nv;data<=nd;count<=nc;cursor<=next_cursor;for(g=0;g<DEPTH;g=g+1)age[g]<=next_age[g];end
 always @* order=no;
endmodule
