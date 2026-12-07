`timescale 1ns/1ps
// RV32C integer decompressor (no F/D, RV64, Zcb, Zcmp or Zcmt).
// Reserved encodings expand to zero so the normal decoder raises illegal.
// HINTs expand to base instructions with no architectural effect.
module rvc_decode(input [15:0] c, output reg [31:0] instruction);
    wire [4:0] rd=c[11:7], rs2=c[6:2];
    wire [4:0] rp1={2'b01,c[9:7]}, rp2={2'b01,c[4:2]};
    wire [11:0] ci={{7{c[12]}},c[6:2]};
    wire [11:0] addsp={ {3{c[12]}},c[4:3],c[5],c[2],c[6],4'b0 };
    wire [11:0] add4sp={2'b0,c[10:7],c[12:11],c[5],c[6],2'b0};
    wire [11:0] cl={5'b0,c[5],c[12:10],c[6],2'b0};
    wire [11:0] lwsp={4'b0,c[3:2],c[12],c[6:4],2'b0};
    wire [11:0] swsp={4'b0,c[8:7],c[12:9],2'b0};
    wire [20:0] cj={{10{c[12]}},c[8],c[10:9],c[6],c[7],c[2],c[11],c[5:3],1'b0};
    wire [12:0] cb={{5{c[12]}},c[6:5],c[2],c[11:10],c[4:3],1'b0};
    function [31:0] itype;
        input [11:0] imm; input [4:0] r1; input [2:0] f3;
        input [4:0] dest; input [6:0] opcode;
        begin itype={imm,r1,f3,dest,opcode}; end
    endfunction
    function [31:0] store;
        input [11:0] imm; input [4:0] r1,r2;
        begin store={imm[11:5],r2,r1,3'b010,imm[4:0],7'h23}; end
    endfunction
    always @(*) begin
        instruction=0;
        case(c[1:0])
            2'b00: case(c[15:13])
                3'b000: if(add4sp!=0) instruction=itype(add4sp,5'd2,0,rp2,7'h13);
                3'b010: instruction=itype(cl,rp1,3'b010,rp2,7'h03);
                3'b110: instruction=store(cl,rp1,rp2);
                default: begin end
            endcase
            2'b01: case(c[15:13])
                3'b000: instruction=itype(ci,rd,0,rd,7'h13); // ADDI/NOP/HINT
                3'b001,3'b101: instruction={cj[20],cj[10:1],cj[11],cj[19:12],
                    (c[15:13]==3'b001 ? 5'd1 : 5'd0),7'h6f};
                3'b010: instruction=itype(ci,0,0,rd,7'h13); // LI/HINT
                3'b011: begin
                    if(rd==2) begin
                        if(addsp!=0) instruction=itype(addsp,5'd2,0,5'd2,7'h13);
                    end else if(ci!=0) instruction={{15{c[12]}},c[6:2],rd,7'h37};
                end
                3'b100: case(c[11:10])
                    2'b00: if(!c[12]) instruction=itype({7'b0,c[6:2]},rp1,3'b101,rp1,7'h13);
                    2'b01: if(!c[12]) instruction=itype({7'b0100000,c[6:2]},rp1,3'b101,rp1,7'h13);
                    2'b10: instruction=itype(ci,rp1,3'b111,rp1,7'h13);
                    2'b11: if(!c[12]) case(c[6:5])
                        2'b00: instruction={7'h20,rp2,rp1,3'b000,rp1,7'h33};
                        2'b01: instruction={7'h00,rp2,rp1,3'b100,rp1,7'h33};
                        2'b10: instruction={7'h00,rp2,rp1,3'b110,rp1,7'h33};
                        2'b11: instruction={7'h00,rp2,rp1,3'b111,rp1,7'h33};
                    endcase
                endcase
                3'b110,3'b111: instruction={cb[12],cb[10:5],5'd0,rp1,
                    (c[13] ? 3'b001 : 3'b000),cb[4:1],cb[11],7'h63};
                default: begin end
            endcase
            2'b10: case(c[15:13])
                3'b000: if(!c[12]) instruction=itype({7'b0,c[6:2]},rd,3'b001,rd,7'h13);
                3'b010: if(rd!=0) instruction=itype(lwsp,5'd2,3'b010,rd,7'h03);
                3'b100: begin
                    if(!c[12]) begin
                        if(rs2!=0) instruction={7'b0,rs2,5'b0,3'b0,rd,7'h33}; // MV/HINT
                        else if(rd!=0) instruction=itype(0,rd,0,0,7'h67); // JR
                    end else begin
                        if(rs2!=0) instruction={7'b0,rs2,rd,3'b0,rd,7'h33}; // ADD/HINT
                        else if(rd!=0) instruction=itype(0,rd,0,5'd1,7'h67); // JALR
                        else instruction=32'h00100073; // EBREAK
                    end
                end
                3'b110: instruction=store(swsp,5'd2,rs2);
                default: begin end
            endcase
            default: begin end
        endcase
    end
endmodule
