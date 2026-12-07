# Minimal RV32E ASIC experiment

## How it works

A multicycle RV32E CPU executes fixed-width 32-bit instructions. Its 16-register file has one read port; the ALU serves arithmetic, addresses, branch targets and PC stepping. Shifts execute one bit per cycle. Register x0 is zero; software initializes the other registers. The memory interface permits one outstanding request and keeps its payload stable until the response is accepted.

The core supports M-mode only, Zicsr, Zifencei, direct traps and MRET. WFI acts as a NOP. The implemented CSR addresses are mstatus, misa, mie, mtvec, mstatush, mscratch, mepc, mcause, mtval, mip and read-only zero machine identification registers. MISA reads `0x40000010`. MSTATUS implements MIE/MPIE with MPP fixed to M; MTVEC is direct-only. Unimplemented CSRs/extensions and encodings using x16–x31 as actual register operands trap. Immediate CSR operands and shift amounts can still use all five encoding bits.

There is no hardware M, A or C extension, supervisor/user mode, PMP, MMU, instruction cache, data cache or cycle/instret counter. Misaligned halfword/word accesses trap. The timer and GPIO provide the basic facilities for a trusted M-mode OS and an external Ethernet controller.

The external PSRAM controller is retained from the previous ASIC profile. One RAM A on the standard Tiny Tapeout QSPI Pmod provides 8 MiB, using mode-0 SPI rather than quad transfers. The clock must be **10 MHz with approximately 50% duty cycle**. A word transfer takes 64 SPI clocks. Power-up/QPI-exit/reset sequencing and a RAM write/read probe precede the UART boot prompt.

## Pins

| Pin | Function |
|---|---|
| `clk`, `rst_n`, `ena` | 10 MHz clock, active-low reset, harness enable |
| `ui[0]` | Synchronized external interrupt |
| `ui[1]` | Synchronized GPIO input / Ethernet MISO |
| `ui[3]` | UART RX, 115200 baud, 8N1 |
| `uo[0]` | GPIO0 / software Ethernet SCK |
| `uo[1]` | GPIO1 / software Ethernet MOSI |
| `uo[2]` | GPIO2 / software Ethernet CS, resets high |
| `uo[3]` | GPIO3 / optional Ethernet reset |
| `uo[4]` | UART TX |
| `uo[5]` | PSRAM controller initialized |
| `uo[6]` | Sticky UART receive overrun |
| `uo[7]` | GPIO4 / firmware test pass |
| `uio[0]` | Flash CS, inactive |
| `uio[1]`, `uio[2]`, `uio[3]` | PSRAM MOSI, MISO, SCK |
| `uio[4]`, `uio[5]` | PSRAM SD2/SD3, high in SPI mode |
| `uio[6]`, `uio[7]` | RAM A CS; RAM B CS inactive |

Unused inputs should be low, UART RX idle high. The bidirectional pins release while `ena` is low. GPIO bit-banging is a software interface, not an Ethernet MAC or TCP/IP engine.

## Memory map

| Address | Function |
|---|---|
| `0x00400000–0x004001ff` | Boot ROM, read/execute only |
| `0x80000000–0x807fffff` | External PSRAM |
| `0xffff0000` | UART RX available, bit 0 |
| `0xffff0004` | UART RX data; reading consumes the byte |
| `0xffff0008` | UART TX ready, bit 0 |
| `0xffff000c` | UART TX data; poll ready before writing |
| `0xffff0060` | GPIO outputs bits 4:0, read/write |
| `0xffff0064` | GPIO input bit 0=MISO, bit 1=external IRQ |
| `0xffff0080` | 32-bit one-shot countdown timer, in CPU clocks |

A word write of zero disables/acknowledges the timer. A nonzero word write arms it; it counts down to zero and holds the timer IRQ until rewritten. Timer writes must be aligned words. Software maintains longer-term time and reloads the timer as needed. The old CLINT and cycle-counter addresses are absent. Unmapped accesses, ROM writes and instruction fetches from MMIO raise access faults. No data transfer may extend beyond the PSRAM region.

## How to test

Hold reset for at least 20 clocks. The ROM prints `>` after probing RAM. Send a little-endian 32-bit length, raw payload, then little-endian 32-bit additive byte checksum. Invalid length/checksum gives `E` and a new prompt; RAM mismatch gives `M`. Success gives `K` and jumps to `0x80000000`. The existing `scripts/upload.py` handles this protocol.

Programs must use RV32E/ILP32E, no compressed instructions, with startup/BSS initialization. `smoke.bin` is linked at `0x80000000`. `kernel.bin` and `benchmark.bin` are linked at `0x80001000` for fast simulation preloading plus an uploaded jump stub; they are not directly uploaded with the default uploader entry point.

The exercise kernel checks C/libgcc arithmetic, trap context saving, timer interrupts, bus faults, a GPIO SPI byte exchange and an HTTP response over paced UART. It is not an Ethernet driver, TCP/IP stack or complete OS. Its larger payload is preloaded only to reduce simulation time. The UART receive mailbox holds one byte: firmware must consume it before another arrives; console tests deliberately pace input. The ROM executes from local ROM and accepts the tested uninterrupted 115200-baud uploads.

## External hardware

Tiny Tapeout carrier, 10 MHz clock, UART adapter and QSPI PSRAM Pmod. An Ethernet controller may later use the GPIO pins with its own driver. Networking hardware and autonomous flash boot are not integrated. PSRAM SD1 timing assumes at most 25 ns round trip from clock falling edge through memory/board back to the input; see `src/constraints.sdc`.
