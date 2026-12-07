`timescale 1ns/1ps
`default_nettype none
// Private, single-outstanding bus: rv32e_core holds address/data attributes
// through response acceptance. This avoids duplicating those registers here.
module minimal_soc(
 input wire clk,rst,irq_external,miso,
 input wire [7:0] rx_data,input wire rx_valid,output reg rx_ack,
 output reg [7:0] tx_data,output reg tx_valid,input wire tx_ready,
 output reg [4:0] gpio,
 output wire spi_req_valid,input wire spi_req_ready,
 output wire [31:0] spi_req_addr,spi_req_wdata,
 output wire spi_req_write,output wire [2:0] spi_req_size,
 input wire spi_rsp_valid,output wire spi_rsp_ready,input wire [31:0] spi_rsp_data
);
 wire valid,ready,write,fetch,rvalid,rready,error;
 wire [31:0] address,wdata,rdata;wire [2:0] size;
 reg [31:0] timer_count;reg timer_armed;
 wire timer_irq=timer_armed && timer_count==0;
 rv32e_core cpu(.clk(clk),.rst(rst),.req_valid(valid),.req_ready(ready),.req_addr(address),
 .req_wdata(wdata),.req_write(write),.req_fetch(fetch),.req_size(size),
 .rsp_valid(rvalid),.rsp_ready(rready),.rsp_data(rdata),.rsp_error(error),
 .irq_timer(timer_irq),.irq_external(irq_external),.irq_software(1'b0),
 .retire_valid(),.retire_pc(),.retire_instruction(),.retire_write(),.retire_rd(),.retire_data());
 localparam IDLE=0,ISSUE=1,SPI_WAIT=2,RESPONSE=3;
 reg [1:0] state;
 reg response_error;reg [31:0] response_data;
 assign ready=state==IDLE && !rst;
 assign rvalid=state==RESPONSE;
 assign error=response_error;assign rdata=response_data;
 wire [32:0] last={1'b0,address}+{30'b0,size}-33'd1;
 wire ram_hit=address>=32'h80000000 && last<33'h080800000;
 wire rom_hit=address>=32'h00400000 && last<33'h000400200;
 wire [31:0] word_address={address[31:2],2'b0};
 wire rx_status=word_address==32'hffff0000,rx_hit=word_address==32'hffff0004;
 wire tx_status=word_address==32'hffff0008,tx_hit=word_address==32'hffff000c;
 wire gpio_hit=word_address==32'hffff0060,gpio_read=word_address==32'hffff0064;
 wire timer_hit=word_address==32'hffff0080;
 wire io_ok=!fetch && last[31:2]==address[31:2] &&
  (write?(tx_hit || gpio_hit || (timer_hit && size==4)):(rx_status || rx_hit || tx_status || gpio_hit || gpio_read || timer_hit));
 wire bad=last[32] || !(size==1 || size==2 || size==4) || !(ram_hit || (rom_hit && !write) || io_ok);
 wire [31:0] rom_data;
 boot_rom rom(.address(address[8:2]),.data(rom_data));
 wire [31:0] io_data=rx_status?{31'b0,rx_valid}:rx_hit?{24'b0,rx_data}:tx_status?{31'b0,tx_ready}:
  gpio_hit?{27'b0,gpio}:gpio_read?{30'b0,irq_external,miso}:timer_count;
 wire [31:0] local_data=rom_hit?rom_data:io_data;
 wire [3:0] strobe=(size==4?4'b1111:size==2?4'b0011:4'b0001)<<address[1:0];
 wire [31:0] lanes=wdata<<(address[1:0]*8);
 assign spi_req_valid=state==ISSUE && ram_hit && !bad;
 assign spi_req_addr=address;assign spi_req_wdata=wdata;assign spi_req_write=write;assign spi_req_size=size;
 assign spi_rsp_ready=state==SPI_WAIT;
 always @(posedge clk)begin
  if(rst)begin
   state<=IDLE;response_error<=0;response_data<=0;rx_ack<=0;tx_valid<=0;tx_data<=0;
   gpio<=5'b00100;timer_count<=0;timer_armed<=0; // Ethernet CS starts inactive.
  end else begin
   rx_ack<=0;tx_valid<=0;
   if(timer_armed && timer_count!=0)timer_count<=timer_count-1'b1;
   case(state)
    IDLE:if(valid)state<=ISSUE;
    ISSUE:if(ram_hit && !bad)begin if(spi_req_ready)state<=SPI_WAIT;end
     else begin
      state<=RESPONSE;response_error<=bad;response_data<=bad?32'b0:local_data>>(address[1:0]*8);
      if(!bad && io_ok)begin
       if(!write && rx_hit)rx_ack<=1;
       if(write && tx_hit && strobe[0])begin tx_data<=lanes[7:0];tx_valid<=1;end
       if(write && gpio_hit && strobe[0])gpio<=lanes[4:0];
       if(write && timer_hit)begin
        timer_count<=wdata;
        timer_armed<=|wdata;
       end
      end
     end
    SPI_WAIT:if(spi_rsp_valid)begin response_data<=spi_rsp_data;response_error<=0;state<=RESPONSE;end
    RESPONSE:if(rready)state<=IDLE;
    default:state<=IDLE;
   endcase
  end
 end
endmodule
`default_nettype wire
