module origin_queue_hyb04 #(parameter DEPTH=16, AW=$clog2(DEPTH), IN=12, PW=(IN>1?$clog2(IN):1))(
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
 integer i,j,k;
 reg [PW-1:0] p;
 reg [PW:0] rotated;
 reg [IN-1:0] port_mask;
 always @* begin
 retired=0;in_ready=0;alloc_slot=0;nv=valid;nd=data;
 next_cursor=cursor;accepted=0;free_mask=0;grant=0;p=0;rotated=0;port_mask=0;
 for(j=0;j<IN;j=j+1) begin chosen[j]=0;port_id[j]=0;end
 if(!reset) begin
 retired=retire & valid; nv=valid & ~retired;free_mask=~nv;
 for(j=0;j<IN;j=j+1) begin
 rotated={1'b0,cursor}+j; if(rotated>=IN) rotated=rotated-IN;
 p=rotated[PW-1:0];port_id[j]=p;
 for(k=0;k<IN;k=k+1) port_mask[k]=(p==k);
 grant=free_mask & (~free_mask+1'b1);
 for(i=0;i<DEPTH;i=i+1) if(grant[i]) chosen[j]=i;
 if(|grant) begin
 for(k=0;k<IN;k=k+1) if(port_mask[k]) begin in_ready[k]=1;alloc_slot[k*AW+:AW]=chosen[j];end
 if(|(in_valid & port_mask)) begin
 accepted[j]=1;free_mask=free_mask & ~grant;nv=nv|grant;
 for(i=0;i<DEPTH;i=i+1) if(grant[i]) for(k=0;k<IN;k=k+1) if(port_mask[k]) nd[i*32+:32]=in_data[k*32+:32];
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
