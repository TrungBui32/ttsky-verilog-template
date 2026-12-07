"""Pin-level APS6404L SPI/QPI-exit model for the standard TT QSPI Pmod."""
import cocotb
from cocotb.triggers import RisingEdge,FallingEdge,First,Timer,ReadOnly
from cocotb.utils import get_sim_time

class Psram:
    def __init__(self,dut,qpi=True):
        self.dut=dut;self.mem=bytearray(8*1024*1024);self.qpi=qpi
        self.active=False;self.command=0;self.address=0;self.read_bit=0
        self.header=0;self.resets=0;self.reads=0;self.writes=0;self.reset_enable=False
    def outputs(self):return int(self.dut.uio_out.value)
    def dq(self):
        o=self.outputs();return ((o>>1)&1)|(((o>>2)&1)<<1)|(((o>>4)&1)<<2)|(((o>>5)&1)<<3)
    async def run(self):
        cocotb.start_soon(self.miso())
        while True:
            await FallingEdge(self.dut.spi_cs_n)
            self.active=True;self.command=0;self.address=0;self.header=0;self.read_bit=0
            count=0;byte=0;data_bits=0;quad=0;started=get_sim_time(unit='ns');was_qpi=self.qpi
            while True:
                await First(RisingEdge(self.dut.spi_sck),RisingEdge(self.dut.spi_cs_n))
                await ReadOnly()
                if int(self.dut.spi_cs_n.value):break
                if was_qpi:
                    quad=(quad<<4)|self.dq();count+=1
                    if count==2:
                        assert quad==0xf5,f'Expected QPI exit, got {quad:x}'
                        self.qpi=False
                    continue
                bit=self.dq()&1
                if count<8:self.command=(self.command<<1)|bit
                elif count<32:self.address=(self.address<<1)|bit
                else:
                    if self.command==2:
                        byte=(byte<<1)|bit;data_bits+=1
                        if data_bits%8==0:
                            assert self.address<len(self.mem)
                            self.mem[self.address]=byte;self.address+=1;byte=0;self.writes+=1
                    elif self.command==3:self.read_bit+=1
                count+=1;self.header=count
            self.active=False
            # Reset/deselect can abort a frame; external memory is not rolled back.
            if not int(self.dut.rst_n.value) or (hasattr(self.dut,'ena') and not int(self.dut.ena.value)):
                continue
            elapsed=get_sim_time(unit='ns')-started
            assert elapsed<=8000+5,f'PSRAM CE held low {elapsed}ns'
            if was_qpi:assert count==2
            elif count==2: # QPI exit sent to an already-SPI device: incomplete command.
                pass
            elif self.command==0x66:
                assert count==8;self.reset_enable=True
            elif self.command==0x99:
                assert count==8 and self.reset_enable
                self.reset_enable=False;self.resets+=1
            else:
                assert self.command in [2,3],f'Unknown SPI command {self.command:02x}'
                assert self.resets>0,'Memory access before reset sequence'
                assert count in [40,48,64],f'Bad transfer length {count}'
                if self.command==3:self.reads+=1
    async def miso(self):
        while True:
            await FallingEdge(self.dut.spi_sck)
            bit=0
            if self.active and not self.qpi and self.command==3 and self.header>=32:
                address=(self.address+self.read_bit//8)%len(self.mem)
                # The last falling edge prepares a discarded next bit before CS rises.
                bit=(self.mem[address]>>(7-self.read_bit%8))&1
            await Timer(10,unit='ns')
            self.dut.uio_in.value=bit<<2
