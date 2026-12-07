"""Pin-level exercise: timer ISR, C ABI/libgcc, bit-banged SPI and HTTP over UART."""
import struct
from pathlib import Path
import cocotb
from cocotb.clock import Clock
from cocotb.queue import Queue
from cocotb.triggers import ClockCycles,FallingEdge,RisingEdge,Timer,with_timeout
from spi_model import Psram
from test import uart_send,uart_monitor

@cocotb.test()
async def kernel_peripherals(dut):
 dut.clk.value=0;dut.ena.value=1;dut.rst_n.value=0;dut.ui_in.value=8;dut.uio_in.value=0
 ram=Psram(dut,qpi=True)
 # Preload the large kernel to speed simulation; the UART ROM loads a jump stub.
 payload=bytes.fromhex((Path(__file__).parent/'kernel.hex').read_text())
 ram.mem[0x1000:0x11000]=b'\xa5'*65536
 ram.mem[0x1000:0x1000+len(payload)]=payload
 cocotb.start_soon(ram.run());uart=Queue();cocotb.start_soon(uart_monitor(dut,uart))
 completed=[]
 async def ethernet_spi():
  await RisingEdge(dut.rst_n)
  await FallingEdge(dut.eth_cs_n)
  answer=0xa6;sent=0
  dut.ui_in.value=int(dut.ui_in.value)|(2 if answer&128 else 0)
  for n in range(8):
   await RisingEdge(dut.eth_sck);sent=(sent<<1)|int(dut.eth_mosi.value)
   await FallingEdge(dut.eth_sck)
   dut.ui_in.value=(int(dut.ui_in.value)&~2)|(((answer>>(6-n))&1)<<1 if n<7 else 0)
  await RisingEdge(dut.eth_cs_n);assert sent==0x5a,hex(sent);completed.append(sent)
 async def progress():
  for _ in range(10):
   await Timer(2,unit='ms')
   cpu=dut.user_project.soc.cpu
   dut._log.info('Kernel progress pc=%s state=%s cause=%s gpio=%s',cpu.pc.value,cpu.state.value,cpu.mcause.value,dut.uo_out.value)
 cocotb.start_soon(progress())
 cocotb.start_soon(ethernet_spi())
 cocotb.start_soon(Clock(dut.clk,100,unit='ns').start())
 await ClockCycles(dut.clk,20);await FallingEdge(dut.clk);dut.rst_n.value=1
 assert await with_timeout(uart.get(),10,'ms')==ord('>')
 dut._log.info('Kernel test: ROM prompt')
 stub=struct.pack('<II',0x800012b7,0x00028067)
 for byte in struct.pack('<I',len(stub))+stub+struct.pack('<I',sum(stub)):
  await uart_send(dut,byte)
 assert await with_timeout(uart.get(),10,'ms')==ord('K')
 dut._log.info('Kernel test: stub accepted')
 ready=b''
 for expected_byte in b'READY\n':
  byte=await with_timeout(uart.get(),50,'ms');ready+=bytes([byte]);assert byte==expected_byte,ready
 assert ready==b'READY\n',ready
 assert completed==[0x5a]
 dut._log.info('PASS C ABI/software arithmetic, GPIO SPI exchange and at least 3 timer interrupts')
 for byte in b'GET / HTTP/1.0\r\n\r\n':
  await uart_send(dut,byte);await Timer(300,unit='us') # Single-byte RX mailbox: paced console input.
 expected=b'HTTP/1.0 200 OK\r\nContent-Length: 15\r\nContent-Type: text/html\r\nConnection: close\r\n\r\n<h1>rv32e</h1>\n'
 got=bytes([await with_timeout(uart.get(),100,'ms') for _ in expected])
 assert got==expected,got
 await ClockCycles(dut.clk,100)
 assert int(dut.uo_out.value)&0x80,'Kernel did not report pass'
 assert not int(dut.uo_out.value)&0x40,'RX mailbox overran'
 dut._log.info('PASS HTTP request/response over paced UART; kernel=%d bytes (preloaded), SPI reads=%d',len(payload),ram.reads)
