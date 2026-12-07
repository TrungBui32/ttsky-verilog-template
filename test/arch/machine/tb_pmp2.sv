`timescale 1ns/1ps
module tb_pmp2;
 reg clk=0,rst=1;
 always #5 clk=~clk;
 reg [11:0] ra=0,wa=0;reg [31:0] wd=0;reg we=0;
 wire [31:0] rd;wire bad;
 wire [127:0] cfg;wire [511:0] addr;
 csr #(.PMP_ENTRIES(2)) dut(.clk(clk),.rst(rst),
 .csr_raddr_pipe0(ra),.csr_waddr_pipe0(wa),.csr_wdata_pipe0(wd),.csr_rvalid_pipe0(1'b1),.csr_wvalid_pipe0(we),
 .csr_raddr_pipe1(12'b0),.csr_waddr_pipe1(12'b0),.csr_wdata_pipe1(32'b0),.csr_rvalid_pipe1(1'b0),.csr_wvalid_pipe1(1'b0),
 .csr_rdata_pipe0(rd),.csr_rillegal_pipe0(bad),
 .forward_valid(4'b0),.forward_addr(48'b0),.forward_data(128'b0),
 .trap_valid(1'b0),.trap_pc(32'b0),.trap_cause(32'b0),.trap_value(32'b0),.mret_valid(1'b0),.sret_valid(1'b0),
 .irq_software(1'b0),.irq_timer(1'b0),.irq_external(1'b0),.time_value(64'b0),.retire_count(2'b0),
 .pmp_config(cfg),.pmp_address(addr));
 task wr(input [11:0] a,input [31:0] v);begin @(negedge clk);wa=a;wd=v;we=1;@(negedge clk);we=0;end endtask
 task ck(input [11:0] a,input [31:0] v);begin ra=a;#1;if(bad || rd!==v)$fatal(1,"CSR %h got %h expected %h",a,rd,v);end endtask
 integer i;
 initial begin
 repeat(3)@(negedge clk);rst=0;
 ck('h3a0,0);wr('h3b0,'h1234);ck('h3b0,'h1234);wr('h3b1,'h5678);ck('h3b1,'h5678);
 for(i=2;i<16;i=i+1)begin wr('h3b0+i,32'hffffffff);ck('h3b0+i,0);end
 for(i=1;i<4;i=i+1)begin wr('h3a0+i,32'hffffffff);ck('h3a0+i,0);end
 wr('h3a0,'h0202);ck('h3a0,0); // W without R coerces W to zero.
 wr('h3a0,'h8900);ck('h3a0,'h8900); // Entry 1 locked TOR also locks address 0.
 wr('h3b0,0);wr('h3b1,0);wr('h3a0,0);ck('h3b0,'h1234);ck('h3b1,'h5678);ck('h3a0,'h8900);
 if(cfg[127:16]!==0 || addr[511:64]!==0)$fatal(1,"unimplemented entries active");
 $display("PASS two programmable PMP entries, WARL zeros, TOR lock");$finish;
 end
endmodule
