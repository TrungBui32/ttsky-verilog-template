`timescale 1ns/1ps
// SPDX-License-Identifier: Apache-2.0
`default_nettype none
module tt_um_trungbui_rv32e_min(
    input wire [7:0] ui_in,output wire [7:0] uo_out,
    input wire [7:0] uio_in,output wire [7:0] uio_out,output wire [7:0] uio_oe,
    input wire ena,clk,rst_n
);
    wire rst=!rst_n || !ena;
    (* ASYNC_REG="TRUE" *) reg [1:0] irq_sync;
    (* ASYNC_REG="TRUE" *)reg [1:0] miso_sync;
    always @(posedge clk)if(rst)miso_sync<=0;else miso_sync<={miso_sync[0],ui_in[1]};
    always @(posedge clk)if(rst)irq_sync<=0;else irq_sync<={irq_sync[0],ui_in[0]};
    wire [7:0] tx_data,rx_data;wire tx_valid,tx_ready,rx_valid,rx_ack,overrun,tx;
    uart_min #(.CLOCK_HZ(10000000),.BAUD(115200)) uart(
        .clk(clk),.rst(rst),.rx(ui_in[3]),.tx(tx),.tx_data(tx_data),.tx_valid(tx_valid),.tx_ready(tx_ready),
        .rx_data(rx_data),.rx_valid(rx_valid),.rx_ack(rx_ack),.overrun(overrun));
    wire [4:0] gpio;
    wire req,ready,write,rsp,take;wire [31:0] addr,wdata,rdata;wire [2:0] size;
    minimal_soc soc(.clk(clk),.rst(rst),.irq_external(irq_sync[1]),.miso(miso_sync[1]),.rx_data(rx_data),.rx_valid(rx_valid),.rx_ack(rx_ack),
        .tx_data(tx_data),.tx_valid(tx_valid),.tx_ready(tx_ready),.gpio(gpio),
        .spi_req_valid(req),.spi_req_ready(ready),.spi_req_addr(addr),.spi_req_wdata(wdata),.spi_req_write(write),.spi_req_size(size),
        .spi_rsp_valid(rsp),.spi_rsp_ready(take),.spi_rsp_data(rdata));
    wire [3:0] dq_out,dq_oe;wire sck,cs,initialized;
    spi_psram ram(.clk(clk),.rst(rst),.req_valid(req),.req_ready(ready),.req_addr(addr),.req_wdata(wdata),
        .req_write(write),.req_size(size),.rsp_valid(rsp),.rsp_ready(take),.rsp_data(rdata),
        .dq_in({uio_in[5:4],uio_in[2:1]}),.dq_out(dq_out),.dq_oe(dq_oe),.sck(sck),.cs_n(cs),.initialized(initialized));
    assign uio_out={1'b1,cs,dq_out[3:2],sck,dq_out[1:0],1'b1};
    assign uio_oe=ena ? {2'b11,dq_oe[3:2],1'b1,dq_oe[1:0],1'b1} : 8'b0;
    assign uo_out={gpio[4],overrun,initialized,tx,gpio[3:0]};
    wire _unused=&{ui_in[7:4],ui_in[2],uio_in[7:6],uio_in[3],uio_in[0],1'b0};
endmodule
`default_nettype wire
