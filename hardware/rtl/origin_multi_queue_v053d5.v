module origin_multi_queue_v053d5 #(parameter DEPTH=16, AW=$clog2(DEPTH), IN=12, PW=(IN>1?$clog2(IN):1))(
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
 integer i,j,s,n,f,p;
 always @* begin
   retired=0;in_ready=0;alloc_slot=0;
   nv=valid;nd=data;no=0;n=0;s=0;f=-1;p=0;
   next_cursor=cursor;
   if(!reset) begin
     retired=retire & valid;
     nv=valid & ~retired;
     for(i=0;i<DEPTH;i=i+1) begin
       s=order[i*AW+:AW];
       if(i<count && !retired[s]) begin no[n*AW+:AW]=s;n=n+1;end
     end
     for(j=0;j<IN;j=j+1) begin
       p=cursor+j;
       if(p>=IN) p=p-IN;
       f=-1;
       for(i=0;i<DEPTH;i=i+1) if(f<0 && !nv[i]) f=i;
       if(f>=0) begin
         in_ready[p]=1;alloc_slot[p*AW+:AW]=f;
         if(in_valid[p]) begin
           nv[f]=1;nd[f*32+:32]=in_data[p*32+:32];
           no[n*AW+:AW]=f;n=n+1;
           next_cursor=(p==IN-1)?0:p+1;
         end
       end
     end
   end
   nc=n;
 end
 always @(posedge clk) begin
   if(reset) begin valid<=0;data<=0;order<=0;count<=0;cursor<=0;end
   else begin valid<=nv;data<=nd;order<=no;count<=nc;cursor<=next_cursor;end
 end
endmodule
