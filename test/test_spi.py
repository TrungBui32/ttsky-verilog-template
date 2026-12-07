import random
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles,RisingEdge,FallingEdge,Timer,with_timeout
from spi_model import Psram

@cocotb.test()
async def spi_transactions(dut):
    dut.clk.value=0;dut.rst_n.value=0;dut.req_valid.value=0;dut.rsp_ready.value=0
    dut.req_addr.value=0;dut.req_wdata.value=0;dut.req_write.value=0;dut.req_size.value=4;dut.uio_in.value=0
    ram=Psram(dut,qpi=True);cocotb.start_soon(ram.run())
    cocotb.start_soon(Clock(dut.clk,100,unit='ns').start())
    await ClockCycles(dut.clk,10);await FallingEdge(dut.clk);dut.rst_n.value=1
    await with_timeout(RisingEdge(dut.initialized),1,'ms')
    rng=random.Random(12345);checks=0
    async def access(address,size,write=False,data=0):
        nonlocal checks
        expected=int.from_bytes(ram.mem[address:address+size],'little')
        await FallingEdge(dut.clk)
        dut.req_addr.value=0x80000000+address;dut.req_size.value=size
        dut.req_write.value=int(write);dut.req_wdata.value=data;dut.req_valid.value=1
        while True:
            await RisingEdge(dut.clk)
            if int(dut.req_ready.value):break
        await FallingEdge(dut.clk);dut.req_valid.value=0
        await with_timeout(RisingEdge(dut.rsp_valid),1,'ms')
        await Timer(1,unit='ns')
        got=int(dut.rsp_data.value)
        if not write:assert got==expected,(hex(address),size,hex(got),hex(expected))
        else:assert ram.mem[address:address+size]==data.to_bytes(4,'little')[:size]
        for _ in range(4):
            await FallingEdge(dut.clk)
            assert int(dut.rsp_valid.value) and int(dut.rsp_data.value)==got
        dut.rsp_ready.value=1;await FallingEdge(dut.clk);dut.rsp_ready.value=0
        checks+=1
    for address in [0,1,2,0x10000,0x7ffffc]:
        for size in [1,2,4]:
            if address+size<=len(ram.mem):
                await access(address,size,True,0x1234abcd);await access(address,size)
    for _ in range(100):
        size=rng.choice([1,2,4]);address=rng.randrange(0,8*1024*1024-size)
        await access(address,size,True,rng.getrandbits(32));await access(address,size)
    assert ram.resets==1
    dut._log.info('PASS %d SPI requests, byte/halfword/word ordering, last address, backpressure',checks)
