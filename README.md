# RV32IMAC for Tiny Tapeout

ASIC derivative of [Superscalar-RV32IM-Processor](https://github.com/TrungBui32/Superscalar-RV32IM-Processor), targeting SKY130A and the `ttsky27a` template. This branch uses **4×4 = 16 tiles**, within the requested **18-tile maximum**.

The ASIC profile is single issue RV32IMAC with Zicsr/Zifencei, M/S/U privilege modes, delegation, a machine timer, UART boot and **8 MiB external PSRAM**. It retains the original pipeline and architectural features while reducing predictor, arithmetic and memory hardware. The FPGA repository remains separate.

- 10 MHz external clock target; 115200 baud, 8N1 UART.
- Two programmable PMP entries; the other PMP slots are fixed OFF/read-zero.
- Iterative multiply/divide: 33 execution cycles for general 32-bit operations; division special cases finish earlier.
- Two-word instruction buffer, shared SPI memory port, no data cache or on-chip data RAM.
- Misaligned halfword/word accesses trap. `satp` supports Bare only; there is no Sv32 MMU. This profile does not boot standard Linux.

See [hardware and boot instructions](docs/info.md), [porting decisions](docs/porting.md) and [validation](docs/validation.md). The footprint and clock are targets until the physical results in validation establish otherwise.

## Build and test

Requirements: Icarus Verilog, Yosys, a RISC-V bare-metal GCC toolchain, Python and `test/requirements.txt`.

```sh
python3 scripts/build_firmware.py
bash scripts/test_units.sh
python3 scripts/test_rvc.py
bash scripts/prove_pmp.sh
python3 -m pip install -r test/requirements.txt
(cd test && make -f Makefile.spi && make)
```

`src/boot_rom.v` and `test/*.hex` are generated, committed fixtures; rebuilding must leave them unchanged. The pin-level tests work without installing the firmware toolchain.

For architectural regressions, provide upstream `riscv-tests` and `riscv-test-env` checkouts:

```sh
python3 scripts/test_arch.py --riscv-tests /path/to/riscv-tests --env /path/to/riscv-test-env/p
```

For the larger board self-test through the actual UART/SPI interfaces:

```sh
(cd test && PROGRAM_BIN=../runs/firmware/selftest.bin make)
```

For synthesis through GDS, use LibreLane 3.0.17, the matching SKY130A PDK and the pinned support-tool revision described in [validation](docs/validation.md), then run `bash scripts/harden.sh`. This creates local artifacts only. Nothing is pushed or submitted automatically by that script.
