`timescale 1ns/1ps
module tb_rvc_decode;
    reg [15:0] c;
    wire [31:0] instruction;
    rvc_decode dut(c,instruction);
    reg [47:0] vectors[0:49151];
    reg [2047:0] file_name;
    integer i;
    initial begin
        if(!$value$plusargs("vectors=%s",file_name))$fatal(1,"vectors required");
        $readmemh(file_name,vectors);
        for(i=0;i<49152;i++)begin
            c=vectors[i][47:32];#1;
            if(instruction!==vectors[i][31:0])$fatal(1,"compressed=%h got=%h expected=%h",c,instruction,vectors[i][31:0]);
        end
        $display("PASS all 49152 compressed encodings against GNU disassembly/assembly");$finish;
    end
endmodule
