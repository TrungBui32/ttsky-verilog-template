"""Same binary, PSRAM, clock and GPIO timing markers for both CPU variants."""
import hashlib,json,struct
from pathlib import Path
import cocotb
from cocotb.clock import Clock
from cocotb.queue import Queue
from cocotb.triggers import ClockCycles,FallingEdge,RisingEdge,with_timeout
from cocotb.utils import get_sim_time
from spi_model import Psram
from test import uart_send,uart_monitor
@cocotb.test()
async def memory_workload(dut):
 dut.clk.value=0;dut.ena.value=1;dut.rst_n.value=0;dut.ui_in.value=8;dut.uio_in.value=0
 ram=Psram(dut,qpi=True);payload=bytes.fromhex((Path(__file__).parent/'benchmark.hex').read_text())
 ram.mem[0x1000:0x1000+len(payload)]=payload
 cocotb.start_soon(ram.run());queue=Queue();cocotb.start_soon(uart_monitor(dut,queue))
 cocotb.start_soon(Clock(dut.clk,100,unit='ns').start())
 await ClockCycles(dut.clk,20);await FallingEdge(dut.clk);dut.rst_n.value=1
 assert await with_timeout(queue.get(),10,'ms')==ord('>')
 stub=struct.pack('<II',0x800012b7,0x00028067)
 for byte in struct.pack('<I',len(stub))+stub+struct.pack('<I',sum(stub)):await uart_send(dut,byte)
 assert await with_timeout(queue.get(),10,'ms')==ord('K')
 await with_timeout(RisingEdge(dut.bench_start),100,'ms');start=get_sim_time(unit='ns')
 await with_timeout(RisingEdge(dut.bench_pass),100,'ms');stop=get_sim_time(unit='ns')
 result=dict(cycles=round((stop-start)/100),milliseconds=(stop-start)/1e6,clock_hz=10000000,binary_sha256=hashlib.sha256(payload).hexdigest())
 (Path(__file__).parent.parent/'runs/benchmark_result.json').write_text(json.dumps(result,indent=2)+'\n')
 dut._log.info('PASS identical-binary RAM/rotate/checksum benchmark: %s',result)
