`timescale 1ns/1ps
// Bus-functional CPU replacement: test the peripheral bridge in isolation.
module rv32e_core(input clk,rst,output reg req_valid,input req_ready,
 output reg [31:0] req_addr,req_wdata,output reg req_write,req_fetch,
 output reg [2:0] req_size,input rsp_valid,output reg rsp_ready,
 input [31:0] rsp_data,input rsp_error,input irq_timer,irq_external,irq_software,
 output retire_valid,output [31:0] retire_pc,retire_instruction,output retire_write,
 output [4:0] retire_rd,output [31:0] retire_data);
 assign {retire_valid,retire_pc,retire_instruction,retire_write,retire_rd,retire_data}=0;
 initial begin req_valid=0;req_addr=0;req_wdata=0;req_write=0;req_fetch=0;req_size=4;rsp_ready=0;end
endmodule
module tb_peripherals;
 reg clk=0,rst=1;always #5 clk=~clk;
 reg irq=0,miso=0,rx_valid=1,tx_ready=1;reg [7:0] rx_data=8'ha5;
 wire rx_ack,tx_valid;wire [7:0] tx_data;wire [4:0] gpio;
 wire sr,sready,sw,sv,stake;wire [31:0] sa,sd,srd;wire [2:0] ss;
 minimal_soc dut(.clk(clk),.rst(rst),.irq_external(irq),.miso(miso),.rx_data(rx_data),.rx_valid(rx_valid),.rx_ack(rx_ack),
 .tx_data(tx_data),.tx_valid(tx_valid),.tx_ready(tx_ready),.gpio(gpio),
 .spi_req_valid(sr),.spi_req_ready(sready),.spi_req_addr(sa),.spi_req_wdata(sd),.spi_req_write(sw),.spi_req_size(ss),
 .spi_rsp_valid(sv),.spi_rsp_ready(stake),.spi_rsp_data(srd));
 reg pending=0,response=0;integer delay_count=0,spi_requests=0,rx_events=0,tx_events=0,checks=0,cycles=0;
 reg [31:0] captured_addr,captured_data;reg captured_write;reg [2:0] captured_size;
 assign sready=!pending && !response && cycles%3!=0;
 assign sv=response;assign srd=32'h89abcdef;
 always @(posedge clk)if(!rst)begin
  cycles<=cycles+1;
  if(cycles>10000)$fatal(1,"peripheral test timeout");
  if(rx_ack)rx_events<=rx_events+1;
  if(tx_valid)begin tx_events<=tx_events+1;if(tx_data!==8'h5a)$fatal(1,"TX data");end
  if(sr && sready)begin
   pending<=1;delay_count<=5;spi_requests<=spi_requests+1;
   captured_addr<=sa;captured_data<=sd;captured_write<=sw;captured_size<=ss;
  end
  if(pending)begin
   if(sa!==captured_addr || sd!==captured_data || sw!==captured_write || ss!==captured_size)$fatal(1,"SPI payload changed");
   if(delay_count!=0)delay_count<=delay_count-1;
   else begin pending<=0;response<=1;end
  end
  if(response && stake)response<=0;
 end
 task access(input [31:0] address,data,input write,fetch,input [2:0] size,input bad,input [31:0] expected);
  reg [31:0] held;integer n;
  begin
   @(negedge clk);dut.cpu.req_addr=address;dut.cpu.req_wdata=data;dut.cpu.req_write=write;dut.cpu.req_fetch=fetch;dut.cpu.req_size=size;dut.cpu.req_valid=1;
   do @(posedge clk);while(!dut.cpu.req_ready);
   @(negedge clk);dut.cpu.req_valid=0;
   wait(dut.cpu.rsp_valid);#1;
   if(dut.cpu.rsp_error!==bad)$fatal(1,"access error addr=%h got=%b",address,dut.cpu.rsp_error);
   if(!write && !bad && dut.cpu.rsp_data!==expected)$fatal(1,"read addr=%h got=%h expected=%h",address,dut.cpu.rsp_data,expected);
   held=dut.cpu.rsp_data;
   for(n=0;n<4;n=n+1)begin @(negedge clk);if(!dut.cpu.rsp_valid || dut.cpu.rsp_data!==held)$fatal(1,"response not retained");end
   dut.cpu.rsp_ready=1;@(negedge clk);dut.cpu.rsp_ready=0;checks=checks+1;
  end
 endtask
 initial begin
  repeat(5)@(negedge clk);rst=0;
  access('hffff0060,31,1,0,4,0,0);if(gpio!==31)$fatal(1,"GPIO output");
  access('hffff0060,0,0,0,4,0,31);
  access('hffff0061,0,1,0,1,0,0);if(gpio!==31)$fatal(1,"GPIO upper byte changed low bits");
  irq=1;miso=1;access('hffff0064,0,0,0,4,0,3);
  irq=0;miso=0;access('hffff0064,0,0,0,4,0,0);
  access('hffff0000,0,0,0,4,0,1);access('hffff0004,0,0,0,1,0,'ha5);
  if(rx_events!=1)$fatal(1,"RX side effect repeated");
  access('hffff0008,0,0,0,4,0,1);access('hffff000c,'h5a,1,0,1,0,0);
  access('hffff000d,0,1,0,1,0,0);if(tx_events!=1)$fatal(1,"TX side effect repeated");
  access('hffff0080,20,1,0,4,0,0);
  repeat(25)@(negedge clk);if(!dut.timer_irq)$fatal(1,"timer did not fire");
  access('hffff0080,0,0,0,4,0,0);
  access('hffff0080,0,1,0,4,0,0);if(dut.timer_irq)$fatal(1,"timer ack");
  access('hffff0080,1,1,0,1,1,0);if(dut.timer_armed)$fatal(1,"partial timer write changed state");
  access('h00400000,0,0,1,4,0,'h80800137);
  access('h00400001,0,0,0,1,0,'h808001); // bridge returns right-shifted word; CPU selects byte.
  access('h00400000,0,1,0,4,1,0);
  access('hffff0004,0,0,1,4,1,0);if(rx_events!=1)$fatal(1,"instruction fetch consumed RX byte");
  access('h80000000,0,0,1,4,0,'h89abcdef);
  access('h80000001,'h12345678,1,0,1,0,0);
  if(captured_addr!=='h80000001 || captured_data!=='h12345678 || captured_size!=1 || !captured_write)$fatal(1,"RAM byte attributes");
  access('h807ffffc,0,0,0,4,0,'h89abcdef);
  access('h807fffff,0,0,0,1,0,'h89abcdef);
  access('h807ffffe,0,0,0,4,1,0);access('h80800000,0,0,0,4,1,0);
  access('hffffffff,0,0,0,4,1,0);access('h12340000,0,0,0,4,1,0);
  if(spi_requests!=4)$fatal(1,"fault leaked a RAM request");
  $display("PASS peripheral bridge checks=%0d, RAM/MMIO bounds, backpressure, timer, GPIO and single side effects",checks);$finish;
 end
endmodule
