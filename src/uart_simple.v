`timescale 1ns/1ps
// 8N1 UART, one TX byte, 16-byte RX FIFO. RX pin has a two-flop synchronizer.
module uart_simple #(parameter CLOCK_HZ=20312500,BAUD=115200)(
    input clk,rst,input rx,output tx,
    input [7:0] tx_data,input tx_valid,output tx_ready,
    output [7:0] rx_data,output rx_valid,input rx_ack,output reg overrun
);
    localparam DIV=(CLOCK_HZ+BAUD/2)/BAUD;
    reg [9:0] tx_shift;reg tx_busy;reg [3:0] tx_bit;
    integer tx_ticks,rx_ticks;
    (* ASYNC_REG="TRUE" *) reg [1:0] rx_sync;
    reg [1:0] rx_state;reg [2:0] rx_bit;reg [7:0] rx_shift;
    reg [7:0] fifo[0:15];reg [3:0] rd,wr;reg [4:0] count;
    wire pop=rx_ack && count!=0;
    wire push=rx_state==3 && rx_ticks==0 && rx_sync[1];
    wire can_push=count<16 || pop;
    assign tx_ready=!tx_busy;assign tx=tx_busy?tx_shift[0]:1'b1;
    assign rx_valid=count!=0;assign rx_data=fifo[rd];
    always @(posedge clk)begin
        if(rst)begin
            tx_shift<=10'h3ff;tx_busy<=0;tx_bit<=0;tx_ticks<=0;
            rx_sync<=3;rx_ticks<=0;rx_state<=0;rx_bit<=0;rx_shift<=0;
            rd<=0;wr<=0;count<=0;overrun<=0;
        end else begin
            rx_sync<={rx_sync[0],rx};
            if(tx_valid && tx_ready)begin
                tx_shift<={1'b1,tx_data,1'b0};tx_busy<=1;tx_bit<=0;tx_ticks<=DIV-1;
            end else if(tx_busy)begin
                if(tx_ticks!=0)tx_ticks<=tx_ticks-1;
                else begin
                    tx_ticks<=DIV-1;tx_shift<={1'b1,tx_shift[9:1]};
                    if(tx_bit==9)tx_busy<=0;else tx_bit<=tx_bit+1'b1;
                end
            end
            if(rx_ticks!=0)rx_ticks<=rx_ticks-1;
            else case(rx_state)
                0:if(!rx_sync[1])begin rx_state<=1;rx_ticks<=DIV/2-1;end
                1:if(!rx_sync[1])begin rx_state<=2;rx_bit<=0;rx_ticks<=DIV-1;end else rx_state<=0;
                2:begin
                    rx_shift[rx_bit]<=rx_sync[1];rx_ticks<=DIV-1;
                    if(rx_bit==7)rx_state<=3;else rx_bit<=rx_bit+1'b1;
                end
                3:rx_state<=0;
            endcase
            if(pop)rd<=rd+1'b1;
            if(push)begin
                if(can_push)begin fifo[wr]<=rx_shift;wr<=wr+1'b1;end
                else overrun<=1;
            end
            case({push && can_push,pop})2'b10:count<=count+1'b1;2'b01:count<=count-1'b1;default:begin end endcase
        end
    end
endmodule
