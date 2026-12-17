module origin_hca_matrix #(parameter DEPTH=64)(
 input clk,reset,start,input [6:0] k_len,
 input [2047:0] matrix_a,matrix_b,
 output ready,output reg done,output [511:0] result);
 reg [2047:0] a,b;
 reg [6:0] k;
 reg [10:0] cursor;
 reg [11:0] pending;
 reg [383:0] tasks;
 reg [2:0] state;
 wire [11:0] accept;
 wire idle;
 // Idle can advertise availability without start; reject invalid presented commands.
 wire length_ok=(k_len>=7'd1)&&(k_len<=7'd64);
 assign ready=!reset&&(state==0)&&(!start||length_ok);
 origin_hca_system_opt #(.DEPTH(DEPTH)) engine(clk,reset,1'b1,state==1,pending,tasks,accept,result,idle);
 integer i,t,row,col,kk;
 always @(posedge clk) begin
 if(reset) begin state<=0;done<=0;pending<=0;cursor<=0;k<=0;a<=0;b<=0;tasks<=0;end
 else begin
 done<=0;
 case(state)
 0: if(start && ready) begin a<=matrix_a;b<=matrix_b;k<=k_len;cursor<=0;state<=1;end
 1: state<=2;
 2: begin
 if((pending & ~accept)!=0) pending<=pending & ~accept;
 else if(cursor==16*k) begin pending<=0;state<=3;end
 else begin
 for(i=0;i<12;i=i+1) begin
 t=cursor+i;row=(t%16)/4;col=t%4;kk=t/16;
 if(t<16*k) begin pending[i]<=1;tasks[i*32+:32]<={12'b0,t[3:0],a[(row*64+kk)*8+:8],b[(kk*4+col)*8+:8]};end
 else pending[i]<=0;
 end
 if(cursor+12>=16*k) cursor<=16*k;else cursor<=cursor+12;
 end
 end
 3: if(idle) begin done<=1;state<=0;end
 default: begin state<=0;pending<=0;end
 endcase
 end
 end
endmodule
