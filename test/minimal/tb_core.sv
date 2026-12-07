`timescale 1ns/1ps
module tb_min_core;
 parameter EMBEDDED=1;
 reg clk=0,rst=1;always #5 clk=~clk;
 wire valid,ready,write,fetch,rready;
 wire [31:0] addr,wd;wire [2:0] size;
 reg rv=0,error=0;reg [31:0] data=0;
 reg timer_irq=0,external_irq=0,software_irq=0,injected=0;integer irq_cause=0;
 wire retired,rwrite;wire [31:0] rpc,ri,rddata;wire [4:0] rd;
 rv32e_core #(.EMBEDDED(EMBEDDED),.RESET_PC(32'h80000000)) dut(
 .clk(clk),.rst(rst),.req_valid(valid),.req_ready(ready),.req_addr(addr),.req_wdata(wd),.req_write(write),.req_fetch(fetch),.req_size(size),
 .rsp_valid(rv),.rsp_ready(rready),.rsp_data(data),.rsp_error(error),.irq_timer(timer_irq),.irq_external(external_irq),.irq_software(software_irq),
 .retire_valid(retired),.retire_pc(rpc),.retire_instruction(ri),.retire_write(rwrite),.retire_rd(rd),.retire_data(rddata));
 reg [31:0] mem[0:65535];
 reg [31:0] random_state=1,held_addr,held_wd;
 reg held_write,held_fetch,pending=0;reg [2:0] held_size;
 integer wait_cycles=0,seed=0,cycles=0,retire_count=0,requests=0,trap_count=0;
 integer i,lane,unused,trace_fd=0,stop_retire=0,max_cycles=2000000;
 reg [31:0] tohost=0,bad_word=32'hffffffff;
 reg [2047:0] image,trace_path;
 assign ready=!pending && !rv && (seed==0 || random_state[2:0]!=0);
 always @(posedge clk)if(!rst)begin
  cycles<=cycles+1;
  random_state<={random_state[30:0],random_state[31]^random_state[21]^random_state[1]^random_state[0]};
  if(cycles>max_cycles)$fatal(1,"timeout pc=%h state=%d cause=%h epc=%h tval=%h",dut.pc,dut.state,dut.mcause,dut.mepc,dut.mtval);
  if(dut.state==13)trap_count<=trap_count+1;
  if(rv && rready)begin rv<=0;pending<=0;end
  if(irq_cause!=0 && !injected && valid && ready && !write && !fetch && addr==32'h80020000)begin
   injected<=1;
   if(irq_cause==3)software_irq<=1;
   if(irq_cause==7)timer_irq<=1;
   if(irq_cause==11)external_irq<=1;
  end
  if(dut.state==13 && dut.exception_cause[31])begin software_irq<=0;timer_irq<=0;external_irq<=0;end
  if(valid && ready)begin
   if(!(size==1 || size==2 || size==4))$fatal(1,"bad size");
   held_addr<=addr;held_wd<=wd;held_write<=write;held_fetch<=fetch;held_size<=size;
   pending<=1;wait_cycles<=seed==0?0:{29'b0,random_state[5:3]};requests<=requests+1;
  end
  if(pending)begin
   if(addr!==held_addr || wd!==held_wd || write!==held_write || fetch!==held_fetch || size!==held_size)
    $fatal(1,"core changed payload before response");
   if(wait_cycles!=0)wait_cycles<=wait_cycles-1;
   else if(!rv)begin
    rv<=1;error<=held_addr<32'h80000000 || held_addr+held_size>32'h80040000 || held_addr==bad_word;
    data<=0;
    if(held_addr>=32'h80000000 && held_addr+held_size<=32'h80040000 && held_addr!=bad_word)begin
     data<=mem[(held_addr-32'h80000000)>>2]>>(held_addr[1:0]*8);
     if(held_write)for(lane=0;lane<4;lane=lane+1)if(lane<held_size)
      mem[(held_addr-32'h80000000)>>2][(held_addr[1:0]+lane)*8+:8]<=held_wd[lane*8+:8];
    end
   end
  end
 end
 always @(negedge clk)if(!rst)begin
  if(retired)begin
   retire_count=retire_count+1;
   if(trace_fd)$fdisplay(trace_fd,"%08x %08x %0d %0d %08x",rpc,ri,rwrite,rd,rddata);
  end
  if((stop_retire!=0 && retire_count==stop_retire) || (tohost>=32'h80000000 && mem[(tohost-32'h80000000)>>2]!=0))begin
   if(stop_retire==0 && mem[(tohost-32'h80000000)>>2]!==1)
    $fatal(1,"FAIL result=%h pc=%h cause=%h epc=%h tval=%h",mem[(tohost-32'h80000000)>>2],dut.pc,dut.mcause,dut.mepc,dut.mtval);
   $display("PASS E=%0d seed=%0d cycles=%0d retired=%0d requests=%0d traps=%0d",EMBEDDED,seed,cycles,retire_count,requests,trap_count);$finish;
  end
 end
 initial begin
  for(i=0;i<65536;i=i+1)mem[i]=0;
  if(!$value$plusargs("mem=%s",image))$fatal(1,"image required");
  unused=$value$plusargs("irq=%d",irq_cause);
  unused=$value$plusargs("seed=%d",seed);unused=$value$plusargs("tohost=%h",tohost);
  unused=$value$plusargs("stop_retire=%d",stop_retire);unused=$value$plusargs("bad_word=%h",bad_word);
  unused=$value$plusargs("max_cycles=%d",max_cycles);
  if($value$plusargs("trace=%s",trace_path))trace_fd=$fopen(trace_path,"w");
  random_state=seed==0?1:seed;
  $readmemh(image,mem);repeat(5)@(negedge clk);rst=0;
 end
endmodule
