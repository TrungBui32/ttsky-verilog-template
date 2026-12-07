`timescale 1ns/1ps
// Two adjacent word-aligned memory words. PC may be halfword aligned.
// At PC%4==2 a pair of 32-bit instructions needs a third word: issue slot0
// alone and retry the second instruction at the next PC. No request is lost.
module rvc_fetch(
    input [31:0] pc, word0, word1,
    input [1:0] word_fault,
    output [31:0] instruction0,instruction1,raw0,raw1,
    output [2:0] length0,length1,
    output slot1_valid,
    output [1:0] fault, fault_upper
);
    wire [63:0] shifted={word1,word0} >> (pc[1] ? 16 : 0);
    wire [31:0] first=shifted[31:0];
    assign length0=first[1:0]==3 ? 3'd4 : 3'd2;
    wire [63:0] tail=shifted >> (length0==2 ? 16 : 32);
    wire [31:0] second=tail[31:0];
    assign length1=second[1:0]==3 ? 3'd4 : 3'd2;
    assign slot1_valid=!(pc[1] && length0==4 && length1==4);
    wire [3:0] start0=pc[1] ? 4'd2 : 4'd0;
    wire [3:0] start1=start0+{1'b0,length0};
    wire first_low_error=word_fault[0];
    wire first_high_error=word_fault[1] && start0+{1'b0,length0}>4;
    wire second_low_error=word_fault[0] && start1<4;
    wire second_high_error=word_fault[1] && start1+{1'b0,length1}>4;
    assign fault={slot1_valid && (second_low_error || second_high_error),first_low_error || first_high_error};
    assign fault_upper[0]=!first_low_error && first_high_error;
    assign fault_upper[1]=!second_low_error && second_high_error && start1<4;
    wire [31:0] expanded0,expanded1;
    rvc_decode decode0(first[15:0],expanded0);
    rvc_decode decode1(second[15:0],expanded1);
    assign raw0=length0==2 ? {16'b0,first[15:0]} : first;
    assign raw1=length1==2 ? {16'b0,second[15:0]} : second;
    assign instruction0=fault[0] ? 32'h13 : length0==2 ? expanded0 : first;
    assign instruction1=(!slot1_valid || fault[1]) ? 32'h13 : length1==2 ? expanded1 : second;
endmodule
