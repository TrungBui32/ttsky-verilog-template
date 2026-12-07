`timescale 1ns/1ps
`default_nettype none
// Single-byte receive mailbox, no FIFO. Firmware must consume each byte in time.
module uart_min #(parameter CLOCK_HZ=10000000,BAUD=115200)(
 input wire clk,rst,rx,output wire tx,
 input wire [7:0] tx_data,input wire tx_valid,output wire tx_ready,
 output reg [7:0] rx_data,output reg rx_valid,input wire rx_ack,output reg overrun
);
 localparam DIV=(CLOCK_HZ+BAUD/2)/BAUD;
 localparam CW=$clog2(DIV+1);
 localparam integer RELOAD=DIV-1,HALF_RELOAD=DIV/2-1;
 reg [CW-1:0] tx_ticks,rx_ticks;
 reg [9:0] tx_shift;reg [3:0] tx_bit;reg tx_busy;
 (* ASYNC_REG="TRUE" *)reg [1:0] rx_sync;
 reg [1:0] rx_state;reg [2:0] rx_bit;reg [7:0] rx_shift;
 assign tx_ready=!tx_busy;assign tx=tx_busy?tx_shift[0]:1'b1;
 always @(posedge clk)begin
  if(rst)begin
   tx_ticks<=0;rx_ticks<=0;tx_shift<=10'h3ff;tx_bit<=0;tx_busy<=0;rx_sync<=3;
   rx_state<=0;rx_bit<=0;rx_shift<=0;rx_data<=0;rx_valid<=0;overrun<=0;
  end else begin
   rx_sync<={rx_sync[0],rx};
   if(rx_ack)rx_valid<=0;
   if(tx_valid && tx_ready)begin tx_busy<=1;tx_shift<={1'b1,tx_data,1'b0};tx_bit<=0;tx_ticks<=RELOAD[CW-1:0];end
   else if(tx_busy)begin
    if(tx_ticks!=0)tx_ticks<=tx_ticks-1'b1;
    else begin tx_ticks<=RELOAD[CW-1:0];tx_shift<={1'b1,tx_shift[9:1]};if(tx_bit==9)tx_busy<=0;else tx_bit<=tx_bit+1'b1;end
   end
   if(rx_ticks!=0)rx_ticks<=rx_ticks-1'b1;
   else case(rx_state)
    0:if(!rx_sync[1])begin rx_state<=1;rx_ticks<=HALF_RELOAD[CW-1:0];end
    1:if(!rx_sync[1])begin rx_state<=2;rx_bit<=0;rx_ticks<=RELOAD[CW-1:0];end else rx_state<=0;
    2:begin rx_shift[rx_bit]<=rx_sync[1];rx_ticks<=RELOAD[CW-1:0];if(rx_bit==7)rx_state<=3;else rx_bit<=rx_bit+1'b1;end
    3:begin
     rx_state<=0;
     if(rx_sync[1])begin
      if(!rx_valid || rx_ack)begin rx_data<=rx_shift;rx_valid<=1;end else overrun<=1;
     end
    end
   endcase
  end
 end
endmodule
`default_nettype wire
