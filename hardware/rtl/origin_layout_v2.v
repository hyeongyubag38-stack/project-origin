// R03.1: independent parameterized layout calculator, byte operands.
module origin_layout_v2 #(
 parameter ROWS=4,COLS=4,MAX_K=64,BANKS=2,
 parameter RW=(ROWS>1?$clog2(ROWS):1),
 parameter CW=(COLS>1?$clog2(COLS):1),
 parameter KW=(MAX_K>1?$clog2(MAX_K):1),
 parameter BW=(BANKS>1?$clog2(BANKS):1),
 parameter AW=((ROWS+COLS)*MAX_K*BANKS>1?$clog2((ROWS+COLS)*MAX_K*BANKS):1)
)(
 input wire [RW-1:0] row,
 input wire [CW-1:0] col,
 input wire [KW-1:0] k,
 input wire [BW-1:0] bank,
 output wire valid,
 output wire [AW-1:0] addr_a,addr_b
);
 localparam A_BYTES=ROWS*MAX_K;
 localparam BANK_BYTES=(ROWS+COLS)*MAX_K;
 assign valid=(row<ROWS)&&(col<COLS)&&(k<MAX_K)&&(bank<BANKS);
 assign addr_a=valid ? bank*BANK_BYTES+row*MAX_K+k : 0;
 assign addr_b=valid ? bank*BANK_BYTES+A_BYTES+col*MAX_K+k : 0;
endmodule
