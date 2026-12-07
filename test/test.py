"""RTL and gate-level tests through the actual TT pins (UART + SPI PSRAM)."""
import os,struct
from pathlib import Path
import cocotb
from cocotb.clock import Clock
from cocotb.queue import Queue
from cocotb.triggers import ClockCycles,FallingEdge,Timer,with_timeout
from spi_model import Psram

BIT_NS=8700
async def uart_send(dut,byte):
    dut.ui_in.value=0
    await Timer(BIT_NS,unit='ns')
    for b in range(8):
        dut.ui_in.value=((byte>>b)&1)<<3
        await Timer(BIT_NS,unit='ns')
    dut.ui_in.value=8
    await Timer(BIT_NS,unit='ns')

async def uart_monitor(dut,queue):
    while True:
        await FallingEdge(dut.uart_tx)
        await Timer(BIT_NS*1.5,unit='ns')
        value=0
        for b in range(8):
            value|=int(dut.uart_tx.value)<<b
            await Timer(BIT_NS,unit='ns')
        assert int(dut.uart_tx.value)==1,'UART stop bit'
        queue.put_nowait(value)

@cocotb.test()
async def boot_and_execute(dut):
    dut.clk.value=0;dut.ena.value=1;dut.rst_n.value=0;dut.ui_in.value=8;dut.uio_in.value=0
    ram=Psram(dut,qpi=True);cocotb.start_soon(ram.run())
    uart=Queue();cocotb.start_soon(uart_monitor(dut,uart))
    cocotb.start_soon(Clock(dut.clk,100,unit='ns').start())
    await ClockCycles(dut.clk,20);await FallingEdge(dut.clk);dut.rst_n.value=1
    first=await with_timeout(uart.get(),10,'ms')
    assert first==ord('>'),f'Boot probe failed: UART {first:02x}'
    dut._log.info('Boot prompt received; PSRAM probe passed')
    # Reject a zero-length image and recover to a new prompt.
    for b in b'\0\0\0\0':await uart_send(dut,b)
    assert await with_timeout(uart.get(),5,'ms')==ord('E')
    assert await with_timeout(uart.get(),5,'ms')==ord('>')
    payload=Path(os.environ['PROGRAM_BIN']).read_bytes() if 'PROGRAM_BIN' in os.environ else bytes.fromhex((Path(__file__).resolve().parent/'smoke.hex').read_text())
    bad_frame=struct.pack('<I',len(payload))+payload+struct.pack('<I',(sum(payload)+1)&0xffffffff)
    for b in bad_frame:await uart_send(dut,b)
    assert await with_timeout(uart.get(),10,'ms')==ord('E')
    assert await with_timeout(uart.get(),5,'ms')==ord('>')
    assert not int(dut.uo_out.value)&1,'Bad-checksum image executed'
    dut._log.info('Invalid length and checksum rejected; uploading valid image')
    frame=struct.pack('<I',len(payload))+payload+struct.pack('<I',sum(payload)&0xffffffff)
    for b in frame:await uart_send(dut,b)
    assert await with_timeout(uart.get(),10,'ms')==ord('K')
    dut._log.info('Image acknowledged; waiting for GPIO pass')
    assert ram.mem[:len(payload)]==payload,'Image corrupted in PSRAM'
    for _ in range(10000):
        assert not int(dut.uo_out.value)&2,'Program reported failure'
        if int(dut.uo_out.value)&1:break
        await Timer(1000,unit='ns')
    assert int(dut.uo_out.value)&1,'Program did not set GPIO pass'
    assert not int(dut.uo_out.value)&0x40,'UART RX FIFO overran'
    assert ram.resets==1 and ram.reads>0 and ram.writes>=len(payload)
    assert int(dut.uio_out.value)&0x81==0x81,'Unused flash/RAM-B selected'
    dut._log.info('PASS UART boot + readback/checksum + PSRAM execution, bytes=%d reads=%d writes=%d',len(payload),ram.reads,ram.writes)

    # Disable/reset while instruction fetch may be in progress; pads release.
    await FallingEdge(dut.clk);dut.ena.value=0
    await ClockCycles(dut.clk,20)
    assert int(dut.uio_oe.value)==0,'Pads driven while disabled'
    await FallingEdge(dut.clk);dut.ena.value=1
    assert await with_timeout(uart.get(),10,'ms')==ord('>'),'Warm boot failed'
    assert ram.resets==2 and not int(dut.uo_out.value)&1
    dut._log.info('PASS warm restart from SPI mode and disabled-pad release')
