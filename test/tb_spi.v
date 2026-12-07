`timescale 1ns/1ps
module tb_spi;
 reg clk,rst_n,req_valid,rsp_ready,req_write;
 reg [31:0] req_addr,req_wdata;reg [2:0] req_size;
 wire req_ready,rsp_valid;wire [31:0] rsp_data;
 reg [7:0] uio_in;wire [7:0] uio_out,uio_oe;
 wire [3:0] dq,dq_oe;wire spi_sck,spi_cs_n,initialized;
 spi_psram #(.POWERUP_CYCLES(4),.RESET_CYCLES(4)) dut(.clk(clk),.rst(!rst_n),
  .req_valid(req_valid),.req_ready(req_ready),.req_addr(req_addr),.req_wdata(req_wdata),.req_write(req_write),.req_size(req_size),
  .rsp_valid(rsp_valid),.rsp_ready(rsp_ready),.rsp_data(rsp_data),
  .dq_in({uio_in[5:4],uio_in[2:1]}),.dq_out(dq),.dq_oe(dq_oe),.sck(spi_sck),.cs_n(spi_cs_n),.initialized(initialized));
 assign uio_out={1'b1,spi_cs_n,dq[3:2],spi_sck,dq[1:0],1'b1};
 assign uio_oe={2'b11,dq_oe[3:2],1'b1,dq_oe[1:0],1'b1};
endmodule
