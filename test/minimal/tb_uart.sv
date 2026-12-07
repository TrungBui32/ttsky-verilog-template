`timescale 1ns/1ps
module tb_uart_min;
 reg clk=0,rst=1,rx=1,tx_valid=0,rx_ack=0;always #5 clk=~clk;
 reg [7:0] tx_data=0;wire tx,tx_ready,rx_valid,overrun;wire [7:0] rx_data;
 uart_min #(.CLOCK_HZ(80),.BAUD(10)) dut(.*);
 task bit_time(input bit v);begin rx=v;repeat(8)@(negedge clk);end endtask
 task send(input [7:0] v);integer i;begin bit_time(0);for(i=0;i<8;i=i+1)bit_time(v[i]);bit_time(1);repeat(8)@(negedge clk);end endtask
 integer i;reg [7:0] observed;
 initial begin
  repeat(5)@(negedge clk);rst=0;
  send('ha5);if(!rx_valid || rx_data!=='ha5 || overrun)$fatal(1,"RX mailbox");
  send('h5a);if(!overrun || rx_data!=='ha5)$fatal(1,"overrun must retain unread byte");
  rx_ack=1;@(negedge clk);rx_ack=0;send('hc3);if(!rx_valid || rx_data!=='hc3)$fatal(1,"RX after ack");
  rx_ack=1;@(negedge clk);rx_ack=0;
  // False start shorter than half a bit.
  rx=0;repeat(2)@(negedge clk);rx=1;repeat(30)@(negedge clk);if(rx_valid)$fatal(1,"false start accepted");
  tx_data='h96;tx_valid=1;@(negedge clk);tx_valid=0;
  wait(!tx);repeat(12)@(negedge clk);
  for(i=0;i<8;i=i+1)begin observed[i]=tx;repeat(8)@(negedge clk);end
  if(observed!=='h96 || !tx)$fatal(1,"TX frame got=%h",observed);
  wait(tx_ready);$display("PASS UART RX/TX, retained mailbox, overrun, acknowledgement and false start");$finish;
 end
 initial begin #100000;$fatal(1,"UART timeout");end
endmodule
