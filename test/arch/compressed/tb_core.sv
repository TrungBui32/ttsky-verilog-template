`timescale 1ns/1ps
module tb_compressed_core;
    parameter BASE=32'h80000000;
    parameter SYNC_READS=1;
    reg clk=0,fast_clk=1,rst=1,ir=1,dr=1;
    reg [31:0] mem[0:65535];
    wire [31:0] pc,a0,a1,w0,w1;
    wire [2:0] we0,we1;
    wire [4:0] re0,re1;
    wire [1:0] wi;
    integer i,lane,cycles=0,seed=0,ignored,traps=0,returns=0,sreturns=0,singles=0;
    integer max_cycles=150000,inject=0;
    reg injected=0,atomic_irq=0;
    reg [31:0] random_state=1,bad_word=32'hffffffff,tohost=0;
    reg [2047:0] image;
    wire [31:0] fetch0={pc[31:2],2'b0},fetch1=fetch0+4;
    wire [1:0] ifault={fetch1<BASE || fetch1>=BASE+32'h40000 || fetch1==bad_word,
                       fetch0<BASE || fetch0>=BASE+32'h40000 || fetch0==bad_word};
    wire [31:0] raw0=ifault[0] ? 32'hffffffff : mem[(fetch0-BASE)>>2];
    wire [31:0] raw1=ifault[1] ? 32'hffffffff : mem[(fetch1-BASE)>>2];
    wire [31:0] ram0=a0>=BASE && a0<BASE+32'h40000 ? mem[(a0-BASE)>>2]>>(a0[1:0]*8) : 0;
    wire [31:0] ram1=a1>=BASE && a1<BASE+32'h40000 ? mem[(a1-BASE)>>2]>>(a1[1:0]*8) : 0;
    wire [31:0] timer0,timer1;
    wire timer_hit0,timer_hit1,sw_irq,timer_irq;
    wire [63:0] time_value;
    wire [3:0] st0=we0[2]?4'hf:we0[1]?(4'h3<<a0[1:0]):we0[0]?(4'h1<<a0[1:0]):0;
    wire [3:0] st1=we1[2]?4'hf:we1[1]?(4'h3<<a1[1:0]):we1[0]?(4'h1<<a1[1:0]):0;
    machine_timer timer(.clk(clk),.rst(rst),.addr_pipe0(a0),.addr_pipe1(a1),
        .wdata_pipe0(w0<<(a0[1:0]*8)),.wdata_pipe1(w1<<(a1[1:0]*8)),
        .wstrb_pipe0(st0),.wstrb_pipe1(st1),.rdata_pipe0(timer0),.rdata_pipe1(timer1),
        .hit_pipe0(timer_hit0),.hit_pipe1(timer_hit1),.irq_software(sw_irq),.irq_timer(timer_irq),.time_value(time_value));
    wire [31:0] read0=timer_hit0 ? timer0>>(a0[1:0]*8) : ram0;
    wire [31:0] read1=timer_hit1 ? timer1>>(a1[1:0]*8) : ram1;
    wire [1:0] dfault={!timer_hit1 && !(a1>=BASE && a1<BASE+32'h40000),
                       !timer_hit0 && !(a0>=BASE && a0<BASE+32'h40000)};
    reg [31:0] iq0=0,iq1=0,rq0=0,rq1=0;
    always #2.5 fast_clk=~fast_clk;
    always #5 clk=~clk;
    always @(posedge fast_clk)begin iq0<=raw0;iq1<=raw1;rq0<=read0;rq1<=read1;end
    core #(.PC_INIT(BASE),.ATOMIC_BASE(32'h80000000),.ATOMIC_MASK(32'hff800000),.DUAL_ISSUE(0),.PMP_ENTRIES(2),.BP_ENABLE(0),
        .BP_BITS(2),.BP_BANK_BITS(1),.BP_RAS_DEPTH(2),.CSR_FORWARD_ENABLE(0),.SUPPORT_MISALIGNED(0)) dut(.CLK(clk),.RESET(rst),.locked(1'b1),
        .imem_ready(ir),.dmem_ready(dr),.imem_fault(ifault),.dmem_fault(dfault),
        .irq_software(sw_irq),.irq_timer(timer_irq | atomic_irq),.irq_external(1'b0),.time_value(time_value),
        .Instr_pipe0(SYNC_READS ? iq0 : raw0),.Instr_pipe1(SYNC_READS ? iq1 : raw1),
        .ReadData_in_pipe0(SYNC_READS ? rq0 : read0),.ReadData_in_pipe1(SYNC_READS ? rq1 : read1),
        .dmem_write_intent(wi),.PC(pc),.ALUResult_pipe0(a0),.ALUResult_pipe1(a1),
        .WriteData_out_pipe0(w0),.WriteData_out_pipe1(w1),.MemWrite_out_pipe0(we0),.MemWrite_out_pipe1(we1),
        .LwSizeSel_pipe0(re0),.LwSizeSel_pipe1(re1));
    always @(negedge clk)if(!rst)begin
        if(seed!=0)begin
            random_state={random_state[30:0],random_state[31]^random_state[21]^random_state[1]^random_state[0]};
            ir=random_state[3:0]!=0;dr=random_state[1:0]!=0;
        end
        if(tohost>=BASE && mem[(tohost-BASE)>>2]!=0)begin
            if(mem[(tohost-BASE)>>2]!==1)$fatal(1,"FAIL result=%h pc=%h cause=%h epc=%h tval=%h",mem[(tohost-BASE)>>2],pc,dut.csr_inst.mcause,dut.csr_inst.mepc,dut.csr_inst.mtval);
            if(inject && (!injected || traps!=1))$fatal(1,"interrupt not exercised");
            if($test$plusargs("require_single") && singles==0)$fatal(1,"third-word fallback not exercised");
            if($test$plusargs("require_sret") && sreturns<2)$fatal(1,"SRET not exercised");
            $display("PASS cycles=%0d traps=%0d mret=%0d sret=%0d single=%0d",cycles,traps,returns,sreturns,singles);$finish;
        end
    end
    always @(posedge clk)if(!rst)begin
        cycles++;
        if(inject && !injected &&
           ((inject==1 && dut.atomic_bus_fire && !dut.atomic_bus_write) ||
            (inject==2 && dut.atomic_bus_fire && dut.atomic_bus_write) ||
            (inject==3 && dut.atomic_rsp_valid)))begin atomic_irq<=1;injected<=1;end
        if(dut.irq_fire)begin
            if(dut.atomic_present || dut.atomic_lock_req)$fatal(1,"interrupt split atomic transaction");
            atomic_irq<=0;
        end
        if(cycles>max_cycles)$fatal(1,"timeout pc=%h cause=%h epc=%h tval=%h",pc,dut.csr_inst.mcause,dut.csr_inst.mepc,dut.csr_inst.mtval);
        if(dut.csr_trap_fire)traps++;
        if(dut.mret_fire)returns++;
        if(dut.sret_fire)sreturns++;
        if(dut.WE_PC && !dut.fetch_slot1_valid)singles++;
        if((!ir || !dr) && (we0 || we1))$fatal(1,"write during stall");
        if(dut.csr_trap_pipe0 && (we1 || re1))$fatal(1,"younger memory operation after fault");
        for(lane=0;lane<4;lane++)begin
            if(lane<(we0[2]?4:we0[1]?2:we0[0]?1:0) && a0>=BASE && a0+lane<BASE+32'h40000)
                mem[(a0+lane-BASE)>>2][((a0+lane)&3)*8+:8]<=w0[lane*8+:8];
            if(lane<(we1[2]?4:we1[1]?2:we1[0]?1:0) && a1>=BASE && a1+lane<BASE+32'h40000)
                mem[(a1+lane-BASE)>>2][((a1+lane)&3)*8+:8]<=w1[lane*8+:8];
        end
    end
    initial begin
        for(i=0;i<65536;i++)mem[i]=0;
        if(!$value$plusargs("mem=%s",image))$fatal(1,"image required");
        ignored=$value$plusargs("tohost=%h",tohost);ignored=$value$plusargs("seed=%d",seed);
        ignored=$value$plusargs("inject=%d",inject);
        ignored=$value$plusargs("bad_word=%h",bad_word);ignored=$value$plusargs("cycles=%d",max_cycles);
        random_state=seed==0?1:seed;
        $readmemh(image,mem);repeat(4)@(negedge clk);rst=0;
    end
endmodule
