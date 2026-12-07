# RV32IMAC with external PSRAM

## How it works

A single-issue RV32IMAC processor boots from a 512-byte standard-cell ROM at `0x00400000`. It executes programs from an external APS6404L 8 MiB PSRAM on RAM A of the standard [Tiny Tapeout QSPI Pmod](https://github.com/mole99/qspi-pmod). The Pmod is used in **SPI mode 0**, with SD0 as MOSI and SD1 as MISO; quad data transfers are not implemented. Flash and RAM B remain deselected.

Use a **10 MHz, 50% duty-cycle external clock**. SCK runs at that clock during each memory transaction. A word transfer takes 64 SPI clocks (6.4 µs); bytes and halfwords take 40 and 48 clocks. Request/response and CPU pipeline cycles add overhead. The two-word instruction buffer helps compressed instructions reuse a fetched word. Instruction and data requests share one arbiter, with retained responses and FENCE.I invalidation.

At reset the controller waits 200 µs, exits QPI if necessary, sends reset-enable/reset and waits another 200 µs. The ROM writes/reads a RAM probe before printing `>` on UART. All reset state is implemented in hardware; register-file data does not rely on FPGA power-up initialization.

## External connections

All pins connect through the Tiny Tapeout harness. UART is 115200 baud, 8 data bits, no parity, one stop bit. Keep unused inputs low and UART RX high when idle.

| Port | Function |
|---|---|
| `clk` | 10 MHz external clock |
| `rst_n` | Active-low reset; hold for at least 20 clocks |
| `ena` | Harness enable; low resets the design and releases bidirectional pins |
| `ui[0]` | External machine interrupt, active high, synchronized |
| `ui[3]` | UART RX |
| `uo[3:0]` | GPIO bits 3:0; GPIO0 is firmware test pass |
| `uo[4]` | UART TX |
| `uo[5]` | PSRAM controller initialization completed |
| `uo[6]` | UART RX overrun |
| `uo[7]` | GPIO bit 4 |
| `uio[0]` | Flash CS, held high |
| `uio[1]` | PSRAM SD0 / MOSI |
| `uio[2]` | PSRAM SD1 / MISO; input except during QPI exit |
| `uio[3]` | PSRAM SCK |
| `uio[4]` | PSRAM SD2, held high in SPI mode |
| `uio[5]` | PSRAM SD3, held high in SPI mode |
| `uio[6]` | RAM A CS, active low |
| `uio[7]` | RAM B CS, held high |

## Memory map

| Address | Function |
|---|---|
| `0x00400000–0x004001ff` | Boot ROM, read/execute only |
| `0x80000000–0x807fffff` | 8 MiB PSRAM, read/write/execute and word atomics |
| `0x02000000` | `msip`, bit 0 |
| `0x02004000/04` | `mtimecmp`, low/high word |
| `0x0200bff8/fc` | `mtime`, low/high word; increments each clock |
| `0xffff0000` | UART RX available, bit 0 |
| `0xffff0004` | UART RX byte, read consumes byte |
| `0xffff0008` | UART TX ready, bit 0 |
| `0xffff000c` | UART TX byte; poll ready before writing |
| `0xffff0060` | Five GPIO output bits, read/write |
| `0xffff00a0` | Free-running 32-bit cycle counter, read only |

Unmapped accesses, ROM writes and instruction fetches from MMIO raise access faults. Misaligned halfword/word accesses trap. Word atomics are supported only in PSRAM. There is one hardware master and one hart; external devices must not drive the memory bus while the processor runs.

M/S/U modes, trap delegation and supervisor CSRs are retained. `satp` is WARL zero (Bare), with no address translation or page faults. Software can configure PMP entries 0 and 1; higher entries stay OFF and read zero. Firmware must initialize its registers and BSS, and program PMP before entering S/U mode.

## How to test

Connect the QSPI Pmod, UART RX/TX and ground; select the design, supply the clock and release reset. The ROM prints `>` after its RAM probe. `M` indicates a RAM readback mismatch.

Compile a freestanding program using `-march=rv32imac -mabi=ilp32`, linked at `0x80000000`. `firmware/program.ld` supplies an 8 MiB region, BSS symbols and stack top `0x80800000`; startup code must clear BSS itself. Use `objcopy -O binary` to produce the upload image.

```sh
python3 scripts/build_firmware.py
python3 -m pip install pyserial
python3 scripts/upload.py /dev/ttyUSB0 runs/firmware/smoke.bin
```

The UART protocol is a little-endian 32-bit byte count (2 through 8 MiB), the payload bytes, then the little-endian 32-bit sum of all payload bytes modulo 2³². The ROM reads every written byte back. Invalid length/checksum produces `E` and a new `>`; success produces `K`, executes FENCE/FENCE.I and jumps to `0x80000000`. Reset to upload another program. There is no autonomous flash boot.

`smoke.bin` sets GPIO0. `selftest.bin` additionally tests the final RAM word, signed/subword accesses, AMO/LR-SC, multiply/divide, misaligned/access-fault traps and self-modifying code with FENCE.I. It sets GPIO0 on pass or GPIO1 on failure.

## Timing assumptions

`src/constraints.sdc` times the full design at 100 ns. PSRAM SD1 is constrained relative to the falling edge, with a 25 ns maximum external round trip including SCK output delay, board wiring, memory clock-to-output and return wiring. The minimum external delay is zero for hold checking. These are board requirements, not measured hardware values. The model supplies MISO after 10 ns. Do not lower the clock without also changing SPI framing: a 64-bit frame must remain below the PSRAM's 8 µs maximum CE-low time. Changing the clock also requires rebuilding the UART divisor and power-up/reset wait constants.

## External hardware

Tiny Tapeout QSPI Pmod with an APS6404L-compatible RAM A, a UART adapter, and the Tiny Tapeout carrier/clock source. DDR2, FPGA BRAM and FPGA clocking IP are not used.
