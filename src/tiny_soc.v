`timescale 1ns/1ps
`default_nettype none
// ASIC profile: single issue RV32IMAC, M/S/U Bare, two programmable PMP
// entries, serial arithmetic, no predictor, CSR bypass or misaligned splitting.
module tiny_soc(
    input wire clk,rst,irq_external,
    input wire [7:0] rx_data,input wire rx_valid,output reg rx_ack,
    output reg [7:0] tx_data,output reg tx_valid,input wire tx_ready,
    output reg [4:0] gpio,
    output wire spi_req_valid,input wire spi_req_ready,
    output wire [31:0] spi_req_addr,spi_req_wdata,
    output wire spi_req_write,output wire [2:0] spi_req_size,
    input wire spi_rsp_valid,output wire spi_rsp_ready,input wire [31:0] spi_rsp_data
);
    wire [31:0] pc,instruction0,instruction1,addr0,addr1,wdata0,wdata1;
    wire [1:0] requests,accepts,write_intent;
    wire [2:0] size0,size1;wire invalidate,iready,dready;
    wire [1:0] ifault,dfault;
    reg data_done,data_error;reg [31:0] data_result;
    reg [31:0] ibuf0,ibuf1;reg [28:0] itag0,itag1;reg iv0,iv1,ie0,ie1;
    wire [31:0] first_address={pc[31:2],2'b0};
    wire [31:0] next_address=first_address+32'd4;
    wire first_hit=pc[2] ? iv1 && itag1==pc[31:3] : iv0 && itag0==pc[31:3];
    wire next_hit=next_address[2] ? iv1 && itag1==next_address[31:3] : iv0 && itag0==next_address[31:3];
    wire [31:0] first_word=pc[2]?ibuf1:ibuf0;
    wire [31:0] next_word=next_address[2]?ibuf1:ibuf0;
    wire first_error=pc[2]?ie1:ie0;
    wire next_error=next_address[2]?ie1:ie0;
    wire need_upper=pc[1] && first_word[17:16]==2'b11 && !first_error;
    assign instruction0=first_word;
    assign instruction1=need_upper?next_word:32'b0;
    assign iready=first_hit && (!need_upper || next_hit);
    assign ifault={need_upper && next_hit && next_error,first_hit && first_error};
    assign dready=!requests[0] || data_done;
    assign dfault={1'b0,data_done && data_error};
    wire timer_irq,software_irq;wire [63:0] time_value;
    core #(.DUAL_ISSUE(0),.PMP_ENTRIES(2),.BP_ENABLE(0),.BP_BITS(2),.BP_BANK_BITS(1),.BP_RAS_DEPTH(2),
        .CSR_FORWARD_ENABLE(0),.SUPPORT_MISALIGNED(0),.PC_INIT(32'h00400000),
        .ATOMIC_BASE(32'h80000000),.ATOMIC_MASK(32'hff800000)) cpu(
        .CLK(clk),.RESET(rst),.locked(1'b1),.irq_external(irq_external),.irq_timer(timer_irq),
        .irq_software(software_irq),.time_value(time_value),.PC(pc),
        .Instr_pipe0(instruction0),.Instr_pipe1(instruction1),.imem_ready(iready),.imem_fault(ifault),
        .ReadData_in_pipe0(data_result),.ReadData_in_pipe1(32'b0),.dmem_ready(dready),.dmem_fault(dfault),
        .dmem_request_valid(requests),.dmem_response_accept(accepts),.icache_invalidate(invalidate),
        .dmem_write_intent(write_intent),.dmem_size_pipe0(size0),.dmem_size_pipe1(size1),
        .ALUResult_pipe0(addr0),.ALUResult_pipe1(addr1),.WriteData_out_pipe0(wdata0),.WriteData_out_pipe1(wdata1),
        .MemRead(),.MemWrite_out_pipe0(),.MemWrite_out_pipe1(),.LwSizeSel_pipe0(),.LwSizeSel_pipe1());
    localparam IDLE=0,ISSUE=1,SPI_WAIT=2;
    reg [1:0] state;
    reg owner_fetch,prefer_data,poison;
    reg [31:0] address,write_data;reg write_access;reg [2:0] access_size;
    wire data_request=requests[0] && !data_done;
    wire take_data=data_request && (iready || prefer_data);
    wire [32:0] last_byte={1'b0,address}+{30'b0,access_size}-33'd1;
    wire size_ok=access_size==1 || access_size==2 || access_size==4;
    wire is_ram=address>=32'h80000000 && last_byte<33'h080800000;
    wire is_rom=address>=32'h00400000 && last_byte<33'h000400200;
    wire [31:0] io_word={address[31:2],2'b0};
    wire rx_status_hit=io_word==32'hffff0000;
    wire rx_hit=io_word==32'hffff0004;
    wire tx_status_hit=io_word==32'hffff0008;
    wire tx_hit=io_word==32'hffff000c;
    wire gpio_hit=io_word==32'hffff0060;
    wire cycle_hit=io_word==32'hffff00a0;
    wire timer_hit;wire [31:0] timer_data;
    wire io_read_ok=rx_status_hit || rx_hit || tx_status_hit || gpio_hit || cycle_hit || timer_hit;
    wire io_write_ok=tx_hit || gpio_hit || timer_hit;
    wire io_access=!owner_fetch && last_byte[31:2]==address[31:2] && (write_access?io_write_ok:io_read_ok);
    wire access_error=!size_ok || last_byte[32] || !(is_ram || (is_rom && !write_access) || io_access);
    wire io_fire=state==ISSUE && !access_error && io_access;
    wire [3:0] lane_mask=(access_size==4?4'b1111:access_size==2?4'b0011:4'b0001)<<address[1:0];
    wire [3:0] io_strobe=io_fire && write_access?lane_mask:4'b0;
    wire [31:0] io_write_data=write_data << (address[1:0]*8);
    reg [31:0] cycles;
    wire [31:0] io_read_data=timer_hit?timer_data:rx_status_hit?{31'b0,rx_valid}:rx_hit?{24'b0,rx_data}:
        tx_status_hit?{31'b0,tx_ready}:gpio_hit?{27'b0,gpio}:cycles;
    machine_timer timer(.clk(clk),.rst(rst),.addr_pipe0(address),.addr_pipe1(32'b0),
        .wdata_pipe0(io_write_data),.wdata_pipe1(32'b0),.wstrb_pipe0(io_strobe),.wstrb_pipe1(4'b0),
        .rdata_pipe0(timer_data),.rdata_pipe1(),.hit_pipe0(timer_hit),.hit_pipe1(),
        .irq_timer(timer_irq),.irq_software(software_irq),.time_value(time_value));
    wire [31:0] rom_data;
    boot_rom rom(.address(address[8:2]),.data(rom_data));
    assign spi_req_valid=state==ISSUE && is_ram && !access_error;
    assign spi_req_addr=address;assign spi_req_wdata=write_data;
    assign spi_req_write=write_access;assign spi_req_size=access_size;
    assign spi_rsp_ready=state==SPI_WAIT;
    wire complete=(state==ISSUE && (!is_ram || access_error)) || (state==SPI_WAIT && spi_rsp_valid);
    wire [31:0] response=state==SPI_WAIT ? spi_rsp_data : access_error ? 32'b0 :
        is_rom ? rom_data >> (address[1:0]*8) : io_read_data >> (address[1:0]*8);
    always @(posedge clk)begin
        if(rst)begin
            state<=IDLE;owner_fetch<=0;prefer_data<=0;poison<=0;
            address<=0;write_data<=0;write_access<=0;access_size<=0;
            data_done<=0;data_error<=0;data_result<=0;
            ibuf0<=0;ibuf1<=0;itag0<=0;itag1<=0;iv0<=0;iv1<=0;ie0<=0;ie1<=0;
            cycles<=0;gpio<=0;rx_ack<=0;tx_data<=0;tx_valid<=0;
        end else begin
            cycles<=cycles+1'b1;rx_ack<=0;tx_valid<=0;
            if(accepts[0])begin data_done<=0;data_error<=0;end
            case(state)
                IDLE:if(take_data)begin
                    owner_fetch<=0;address<=addr0;write_data<=wdata0;write_access<=write_intent[0];
                    access_size<=size0;state<=ISSUE;
                end else if(!iready && !invalidate)begin
                    owner_fetch<=1;address<=first_hit?next_address:first_address;
                    write_data<=0;write_access<=0;access_size<=4;poison<=0;state<=ISSUE;
                end
                ISSUE:if(is_ram && !access_error && spi_req_ready)state<=SPI_WAIT;
            endcase
            if(io_fire)begin
                if(rx_hit && !write_access)rx_ack<=1;
                if(tx_hit && io_strobe[0])begin tx_data<=io_write_data[7:0];tx_valid<=1;end
                if(gpio_hit && io_strobe[0])gpio<=io_write_data[4:0];
            end
            if(complete)begin
                state<=IDLE;prefer_data<=owner_fetch;
                if(owner_fetch)begin
                    if(!poison && !invalidate)begin
                        if(address[2])begin ibuf1<=response;itag1<=address[31:3];ie1<=access_error;iv1<=1;end
                        else begin ibuf0<=response;itag0<=address[31:3];ie0<=access_error;iv0<=1;end
                    end
                end else begin data_done<=1;data_result<=response;data_error<=access_error;end
            end
            if(invalidate)begin
                iv0<=0;iv1<=0;
                if(state!=IDLE && owner_fetch)poison<=1;
            end
        end
    end
    wire _unused=&{addr1,wdata1,size1,requests[1],accepts[1],write_intent[1],1'b0};
endmodule
`default_nettype wire
