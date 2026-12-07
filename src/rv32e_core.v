`timescale 1ns/1ps
`default_nettype none
// One instruction and one memory transaction at a time. One RF read port,
// one shared 32-bit ALU, iterative one-bit shifts. No reset on x1..x15.
module rv32e_core #(parameter EMBEDDED=1, parameter RESET_PC=32'h00400000)(
 input wire clk,rst,
 output wire req_valid,input wire req_ready,
 output wire [31:0] req_addr,req_wdata,output wire req_write,req_fetch,
 output wire [2:0] req_size,
 input wire rsp_valid,output wire rsp_ready,input wire [31:0] rsp_data,input wire rsp_error,
 input wire irq_timer,irq_external,irq_software,
 output reg retire_valid,output reg [31:0] retire_pc,retire_instruction,
 output reg retire_write,output reg [4:0] retire_rd,output reg [31:0] retire_data
);
 localparam NREG=EMBEDDED?16:32;
 localparam BOUNDARY=0,FETCH_REQ=1,FETCH_RSP=2,READ_A=3,READ_B=4,
            PC_STEP=5,EXECUTE=6,BR_TARGET=7,SHIFT=8,MEM_REQ=9,MEM_RSP=10,
            CSR_WRITE=11,COMMIT=12,TRAP=13;
 reg [3:0] state;
 reg [31:0] pc,insn,a,b,next_pc;
 wire [31:0] result=a;
 reg wb;
 reg [4:0] shift_left;
 reg [31:0] exception_cause,exception_value;
 reg status_mie,status_mpie;
 reg [2:0] interrupt_enable;
 reg [31:0] mtvec,mscratch,mepc,mcause,mtval;
 wire [6:0] opcode=insn[6:0];wire [2:0] f3=insn[14:12];
 wire [4:0] rd=insn[11:7],rs1=insn[19:15],rs2=insn[24:20];
 wire [31:0] imm_i={{20{insn[31]}},insn[31:20]};
 wire [31:0] imm_s={{20{insn[31]}},insn[31:25],insn[11:7]};
 wire [31:0] imm_b={{19{insn[31]}},insn[31],insn[7],insn[30:25],insn[11:8],1'b0};
 wire [31:0] imm_j={{11{insn[31]}},insn[31],insn[19:12],insn[20],insn[30:21],1'b0};
 wire [31:0] imm_u={insn[31:12],12'b0};
 wire is_csr=opcode==7'h73 && f3!=0;
 wire csr_write_req=f3[1:0]==1 || rs1!=0;
 wire [31:0] csr_source=f3[2]?{27'b0,rs1}:a;
 wire [31:0] pending={20'b0,irq_external,3'b0,irq_timer,3'b0,irq_software,3'b0};
 wire [31:0] mie_value={20'b0,interrupt_enable[2],3'b0,interrupt_enable[1],3'b0,interrupt_enable[0],3'b0};
 wire [31:0] eligible=pending & mie_value;
 wire [31:0] mstatus_value=32'h1800 | {24'b0,status_mpie,3'b0,status_mie,3'b0};
 reg [31:0] csr_data;reg csr_exists;
 always @(*)begin
  csr_exists=1;
  case(insn[31:20])
   12'h300:csr_data=mstatus_value;
   12'h301:csr_data=EMBEDDED?32'h40000010:32'h40000100;
   12'h304:csr_data=mie_value;
   12'h305:csr_data=mtvec;
   12'h310:csr_data=0;
   12'h340:csr_data=mscratch;
   12'h341:csr_data=mepc;
   12'h342:csr_data=mcause;
   12'h343:csr_data=mtval;
   12'h344:csr_data=pending;
   12'hf11,12'hf12,12'hf13,12'hf14:csr_data=0;
   default:begin csr_data=0;csr_exists=0;end
  endcase
 end
 wire used_rd=opcode==7'h37 || opcode==7'h17 || opcode==7'h6f || opcode==7'h67 ||
              opcode==7'h03 || opcode==7'h13 || opcode==7'h33 || is_csr;
 wire used_rs1=opcode==7'h67 || opcode==7'h63 || opcode==7'h03 || opcode==7'h23 ||
               opcode==7'h13 || opcode==7'h33 || (is_csr && !f3[2]);
 wire used_rs2=opcode==7'h63 || opcode==7'h23 || opcode==7'h33;
 reg illegal;
 always @(*)begin
  illegal=EMBEDDED && ((used_rd && rd[4]) || (used_rs1 && rs1[4]) || (used_rs2 && rs2[4]));
  case(opcode)
   7'h37,7'h17,7'h6f:begin end
   7'h67:if(f3!=0)illegal=1;
   7'h63:if(f3==2 || f3==3)illegal=1;
   7'h03:if(!(f3==0 || f3==1 || f3==2 || f3==4 || f3==5))illegal=1;
   7'h23:if(f3>2)illegal=1;
   7'h13:begin
    if(f3==1 && insn[31:25]!=0)illegal=1;
    if(f3==5 && insn[31:25]!=0 && insn[31:25]!=7'h20)illegal=1;
   end
   7'h33:if(insn[31:25]!=0 && !(insn[31:25]==7'h20 && (f3==0 || f3==5)))illegal=1;
   7'h0f:if(f3!=0 && f3!=1)illegal=1;
   7'h73:if(f3==0)begin
    if(insn!=32'h00000073 && insn!=32'h00100073 && insn!=32'h30200073 && insn!=32'h10500073)illegal=1;
   end else if(f3==4 || !csr_exists || (csr_write_req && insn[31:30]==2'b11))illegal=1;
   default:illegal=1;
  endcase
 end
 reg [31:0] alu_a,alu_b;reg subtract;reg [2:0] alu_fn;
 localparam ADD=0,XOR_OP=1,OR_OP=2,AND_OP=3,SLT_OP=4,SLTU_OP=5,PASS_B=6,AND_NOT=7;
 always @(*)begin
  alu_a=a;alu_b=b;subtract=0;alu_fn=ADD;
  if(state==PC_STEP)begin alu_a=pc;alu_b=4;end
  else if(state==BR_TARGET)begin alu_a=pc;alu_b=imm_b;end
  else if(is_csr)begin
   alu_a=csr_data;alu_b=csr_source;
   case(f3[1:0])1:alu_fn=PASS_B;2:alu_fn=OR_OP;default:alu_fn=AND_NOT;endcase
  end else case(opcode)
   7'h37:begin alu_fn=PASS_B;alu_b=imm_u;end
   7'h17:begin alu_a=pc;alu_b=imm_u;end
   7'h6f:begin alu_a=pc;alu_b=imm_j;end
   7'h67,7'h03:alu_b=imm_i;
   7'h23:alu_b=imm_s;
   7'h63:subtract=1;
   7'h13,7'h33:begin
    if(opcode==7'h13)alu_b=imm_i;
    case(f3)
     0:subtract=opcode==7'h33 && insn[30];
     2:begin alu_fn=SLT_OP;subtract=1;end
     3:begin alu_fn=SLTU_OP;subtract=1;end
     4:alu_fn=XOR_OP;
     6:alu_fn=OR_OP;
     7:alu_fn=AND_OP;
     default:begin end
    endcase
   end
   default:begin end
  endcase
 end
 wire [32:0] sum={1'b0,alu_a}+{1'b0,(alu_b ^ {32{subtract}})}+{32'b0,subtract};
 wire less_signed=(alu_a[31]^alu_b[31])?alu_a[31]:sum[31];
 reg [31:0] alu_value;
 always @(*)case(alu_fn)
  ADD:alu_value=sum[31:0];XOR_OP:alu_value=alu_a ^ alu_b;
  OR_OP:alu_value=alu_a | alu_b;AND_OP:alu_value=alu_a & alu_b;
  SLT_OP:alu_value={31'b0,less_signed};SLTU_OP:alu_value={31'b0,!sum[32]};
  PASS_B:alu_value=alu_b;default:alu_value=alu_a & ~alu_b;
 endcase
 reg branch_taken;
 always @(*)case(f3)
  0:branch_taken=sum[31:0]==0;1:branch_taken=sum[31:0]!=0;
  4:branch_taken=less_signed;5:branch_taken=!less_signed;
  6:branch_taken=!sum[32];default:branch_taken=sum[32];
 endcase
 wire [31:0] jump_target=opcode==7'h67 ?{sum[31:1],1'b0}:sum[31:0];
 wire memory_misaligned=(f3[1:0]==1 && sum[0]) || (f3[1:0]==2 && |sum[1:0]);
 wire [4:0] read_index=state==READ_A?rs1:rs2;
 wire [31:0] rf_data;
 reg [31:0] registers[0:NREG-1];
 always @(posedge clk)registers[0]<=0;
 generate if(EMBEDDED)begin: read_e
  assign rf_data=read_index[3:0]==0?32'b0:registers[read_index[3:0]];
 end else begin: read_i
  assign rf_data=read_index==0?32'b0:registers[read_index];
 end endgenerate
 genvar g;
 generate for(g=1;g<NREG;g=g+1)begin: rf_write
  localparam [4:0] INDEX=g;
  always @(posedge clk)if(!rst && state==COMMIT && wb && rd==INDEX)registers[g]<=result;
 end endgenerate
 assign req_valid=!rst && (state==FETCH_REQ || state==MEM_REQ);
 assign req_fetch=state==FETCH_REQ || state==FETCH_RSP;
 assign req_addr=req_fetch?pc:result;
 assign req_wdata=b;
 assign req_write=!req_fetch && opcode==7'h23;
 assign req_size=req_fetch?3'd4:f3[1:0]==0?3'd1:f3[1:0]==1?3'd2:3'd4;
 assign rsp_ready=state==FETCH_RSP || state==MEM_RSP;
 always @(posedge clk)begin
  if(rst)begin
   state<=BOUNDARY;pc<=RESET_PC;insn<=0;a<=0;b<=0;next_pc<=0;wb<=0;shift_left<=0;
   exception_cause<=0;exception_value<=0;status_mie<=0;status_mpie<=0;interrupt_enable<=0;
   mtvec<=0;mscratch<=0;mepc<=0;mcause<=0;mtval<=0;
   retire_valid<=0;retire_pc<=0;retire_instruction<=0;retire_write<=0;retire_rd<=0;retire_data<=0;
  end else begin
   retire_valid<=0;
   case(state)
    BOUNDARY:begin
     wb<=0;
     if(|pc[1:0])begin exception_cause<=0;exception_value<=pc;state<=TRAP;end
     else if(status_mie && |eligible)begin
      exception_cause<=eligible[11]?32'h8000000b:eligible[3]?32'h80000003:32'h80000007;
      exception_value<=0;state<=TRAP;
     end else state<=FETCH_REQ;
    end
    FETCH_REQ:if(req_ready)state<=FETCH_RSP;
    FETCH_RSP:if(rsp_valid)begin
     if(rsp_error)begin exception_cause<=1;exception_value<=pc;state<=TRAP;end
     else begin insn<=rsp_data;state<=READ_A;end
    end
    READ_A:begin a<=rf_data;state<=READ_B;end
    READ_B:begin b<=rf_data;state<=PC_STEP;end
    PC_STEP:begin next_pc<=sum[31:0];state<=EXECUTE;end
    EXECUTE:begin
     if(illegal)begin exception_cause<=2;exception_value<=insn;state<=TRAP;end
     else begin
      wb<=used_rd;
      case(opcode)
       7'h37,7'h17:begin a<=alu_value;state<=COMMIT;end
       7'h13,7'h33:if(f3==1 || f3==5)begin
        a<=a;shift_left<=opcode==7'h13 ?insn[24:20]:b[4:0];state<=SHIFT;
       end else begin a<=alu_value;state<=COMMIT;end
       7'h6f,7'h67:if(|jump_target[1:0])begin exception_cause<=0;exception_value<=jump_target;state<=TRAP;end
        else begin a<=next_pc;next_pc<=jump_target;state<=COMMIT;end
       7'h63:state<=branch_taken?BR_TARGET:COMMIT;
       7'h03,7'h23:if(memory_misaligned)begin
        exception_cause<=opcode==7'h03 ?4:6;exception_value<=sum[31:0];state<=TRAP;
       end else begin a<=sum[31:0];state<=MEM_REQ;end
       7'h0f:state<=COMMIT;
       7'h73:if(is_csr)begin
        a<=csr_data;b<=alu_value;state<=csr_write_req?CSR_WRITE:COMMIT;
       end else if(insn==32'h30200073)begin
        next_pc<=mepc;status_mie<=status_mpie;status_mpie<=1;state<=COMMIT;
       end else if(insn==32'h10500073)state<=COMMIT; // WFI may legally act as a NOP.
       else begin exception_cause<=insn[20]?3:11;exception_value<=0;state<=TRAP;end
       default:state<=BOUNDARY;
      endcase
     end
    end
    BR_TARGET:if(|sum[1:0])begin exception_cause<=0;exception_value<=sum[31:0];state<=TRAP;end
     else begin next_pc<=sum[31:0];state<=COMMIT;end
    SHIFT:if(shift_left==0)state<=COMMIT;
     else begin
      shift_left<=shift_left-1'b1;
      a<=f3==1?{result[30:0],1'b0}:{insn[30] && result[31],result[31:1]};
     end
    MEM_REQ:if(req_ready)state<=MEM_RSP;
    MEM_RSP:if(rsp_valid)begin
     if(rsp_error)begin exception_cause<=opcode==7'h03 ?5:7;exception_value<=result;state<=TRAP;end
     else begin
      if(opcode==7'h03)case(f3)
       0:a<={{24{rsp_data[7]}},rsp_data[7:0]};1:a<={{16{rsp_data[15]}},rsp_data[15:0]};
       4:a<={24'b0,rsp_data[7:0]};5:a<={16'b0,rsp_data[15:0]};default:a<=rsp_data;
      endcase
      state<=COMMIT;
     end
    end
    CSR_WRITE:begin
     case(insn[31:20])
      12'h300:begin status_mie<=b[3];status_mpie<=b[7];end
      12'h304:interrupt_enable<={b[11],b[7],b[3]};
      12'h305:mtvec<={b[31:2],2'b0};12'h340:mscratch<=b;
      12'h341:mepc<={b[31:2],2'b0};12'h342:mcause<=b;12'h343:mtval<=b;
      default:begin end
     endcase
     state<=COMMIT;
    end
    COMMIT:begin
     retire_valid<=1;retire_pc<=pc;retire_instruction<=insn;retire_rd<=rd;
     retire_write<=wb && rd!=0;retire_data<=result;
     pc<=next_pc;state<=BOUNDARY;
    end
    TRAP:begin
     mepc<=pc;mcause<=exception_cause;mtval<=exception_value;
     status_mpie<=status_mie;status_mie<=0;pc<=mtvec;wb<=0;state<=BOUNDARY;
    end
    default:state<=BOUNDARY;
   endcase
  end
 end
endmodule
`default_nettype wire
