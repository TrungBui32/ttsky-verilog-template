`timescale 1ns/1ps
`default_nettype none
// Mode-0 SPI access to one 8 MiB APS6404L PSRAM on the TT QSPI Pmod.
// SCK equals clk during a frame. Its enable, CS and MOSI change only on the
// falling edge; MISO is sampled on rising edges. Thus a 64-bit frame lasts
// 6.4us at 10MHz, below the PSRAM's 8us maximum CE-low time.
module spi_psram #(
    parameter POWERUP_CYCLES=2000, RESET_CYCLES=2000
)(
    input wire clk,rst,
    input wire req_valid,output wire req_ready,
    input wire [31:0] req_addr,req_wdata,input wire req_write,input wire [2:0] req_size,
    output reg rsp_valid,input wire rsp_ready,output reg [31:0] rsp_data,
    input wire [3:0] dq_in,output reg [3:0] dq_out,output wire [3:0] dq_oe,
    output wire sck,output wire cs_n,output wire initialized
);
    localparam POWER=0,QPI_EXIT=1,GAP1=2,RESET_EN=3,GAP2=4,RESET_CMD=5,
               RECOVER=6,IDLE=7,TRANSFER=8,FINISH=9;
    reg [3:0] state;
    reg run,selected,pending,held_write;
    reg [63:0] frame,held_frame;
    reg [5:0] bit_index;
    reg [6:0] frame_bits,held_bits;
    localparam WAIT_BITS=$clog2((POWERUP_CYCLES>RESET_CYCLES?POWERUP_CYCLES:RESET_CYCLES)+1);
    reg [WAIT_BITS-1:0] wait_count;
    assign req_ready=state==IDLE && !pending && !rst;
    assign initialized=state>=IDLE;
    assign sck=clk && run && !rst;
    assign cs_n=!selected || rst;
    assign dq_oe=state==QPI_EXIT ? 4'b1111 : 4'b1101;
    always @(posedge clk)begin
        if(rst)begin pending<=0;held_write<=0;held_frame<=0;held_bits<=0;rsp_valid<=0;rsp_data<=0;end
        else begin
            if(req_valid && req_ready)begin
                pending<=1;held_write<=req_write;held_bits<=7'd32+{1'b0,req_size,3'b0};
                held_frame<=req_write ? {8'h02,1'b0,req_addr[22:0],req_wdata[7:0],req_wdata[15:8],req_wdata[23:16],req_wdata[31:24]} :
                                          {8'h03,1'b0,req_addr[22:0],32'b0};
                rsp_data<=0;
            end
            if(state==TRANSFER && !held_write && bit_index>=32)
                rsp_data[{bit_index[4:3],~bit_index[2:0]}]<=dq_in[1];
            if(state==FINISH && pending && !rsp_valid)rsp_valid<=1;
            if(rsp_valid && rsp_ready)begin rsp_valid<=0;pending<=0;end
        end
    end
    always @(negedge clk)begin
        if(rst)begin
            state<=POWER;run<=0;selected<=0;dq_out<=4'hd;bit_index<=0;
            frame<=0;frame_bits<=0;wait_count<=POWERUP_CYCLES;
        end else case(state)
            POWER:if(wait_count!=0)wait_count<=wait_count-1'b1;
                else begin state<=QPI_EXIT;selected<=1;run<=1;dq_out<=4'hf;bit_index<=0;end
            QPI_EXIT:if(bit_index==0)begin dq_out<=4'h5;bit_index<=1;end
                else begin selected<=0;run<=0;state<=GAP1;wait_count<=2;end
            GAP1:if(wait_count!=0)wait_count<=wait_count-1'b1;
                else begin state<=RESET_EN;selected<=1;run<=1;frame<=64'h6600000000000000;bit_index<=0;dq_out<=4'hc;end
            RESET_EN:if(bit_index==7)begin selected<=0;run<=0;state<=GAP2;wait_count<=2;end
                else begin bit_index<=bit_index+1'b1;frame<=frame<<1;dq_out<={2'b11,1'b0,frame[62]};end
            GAP2:if(wait_count!=0)wait_count<=wait_count-1'b1;
                else begin state<=RESET_CMD;selected<=1;run<=1;frame<=64'h9900000000000000;bit_index<=0;dq_out<=4'hd;end
            RESET_CMD:if(bit_index==7)begin selected<=0;run<=0;state<=RECOVER;wait_count<=RESET_CYCLES;end
                else begin bit_index<=bit_index+1'b1;frame<=frame<<1;dq_out<={2'b11,1'b0,frame[62]};end
            RECOVER:if(wait_count!=0)wait_count<=wait_count-1'b1;else state<=IDLE;
            IDLE:if(pending)begin
                state<=TRANSFER;selected<=1;run<=1;frame<=held_frame;frame_bits<=held_bits;
                bit_index<=0;dq_out<={2'b11,1'b0,held_frame[63]};
            end
            TRANSFER:if({1'b0,bit_index}+7'd1==frame_bits)begin
                selected<=0;run<=0;state<=FINISH;
            end else begin bit_index<=bit_index+1'b1;frame<=frame<<1;dq_out<={2'b11,1'b0,frame[62]};end
            FINISH:if(!pending)state<=IDLE;
            default:state<=POWER;
        endcase
    end
endmodule
`default_nettype wire
