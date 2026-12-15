// Stable slots with relative age bits. No payload or order compaction.
// older[i*DEPTH+j] means slot i precedes slot j, only valid pairs matter.
module origin_queue_rel_v1 #(parameter DEPTH=16,IN=12,AW=(DEPTH>1?$clog2(DEPTH):1),PW=(IN>1?$clog2(IN):1))(
 input clk,reset,input [IN-1:0] in_valid,input [IN*32-1:0] in_data,
 output reg [IN-1:0] in_ready,output reg [IN*AW-1:0] alloc_slot,
 input [DEPTH-1:0] retire,output reg [DEPTH-1:0] valid,
 output reg [DEPTH*32-1:0] data,output reg [DEPTH*DEPTH-1:0] older);
 reg [PW-1:0] cursor,ncursor;
 reg [DEPTH-1:0] nv,free_mask,grant;
 reg [DEPTH*32-1:0] nd;
 reg [DEPTH*DEPTH-1:0] no;
 integer i,j,p,k;
 always @* begin
 nv=valid&~retire;nd=data;no=older;ncursor=cursor;free_mask=~nv;grant=0;in_ready=0;alloc_slot=0;p=0;k=0;
 for(i=0;i<DEPTH;i=i+1) for(j=0;j<DEPTH;j=j+1)
 if(!nv[i]||!nv[j]) no[i*DEPTH+j]=0;
 if(!reset) for(k=0;k<IN;k=k+1) begin
 p=cursor+k;if(p>=IN)p=p-IN;
 grant=free_mask&(~free_mask+1'b1);
 if(|grant) begin
 in_ready[p]=1;
 for(i=0;i<DEPTH;i=i+1) if(grant[i]) begin
 alloc_slot[p*AW+:AW]=i;
 if(in_valid[p]) begin
 nd[i*32+:32]=in_data[p*32+:32];
 for(j=0;j<DEPTH;j=j+1) begin no[j*DEPTH+i]=nv[j];no[i*DEPTH+j]=0;end
 end end
 if(in_valid[p]) begin nv=nv|grant;free_mask=free_mask&~grant;ncursor=p==IN-1?0:p+1;end
 end end
 end
 always @(posedge clk) if(reset) begin valid<=0;data<=0;older<=0;cursor<=0;end
 else begin valid<=nv;data<=nd;older<=no;cursor<=ncursor;end
endmodule
