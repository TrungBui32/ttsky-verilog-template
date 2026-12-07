# Minimal RV32E experiment

This branch tests a smaller ASIC derivative of the original RV32IMAC processor. Experimental measurements are kept in local `runs/` artifacts and reported separately.

- RV32E with Zicsr/Zifencei, 16 integer registers, one outstanding instruction.
- Multicycle controller, one register-file read port, shared ALU, iterative shifts.
- M-mode only; direct traps, MRET, timer/external interrupts and a small CSR bank.
- No hardware multiply/divide, atomics, compressed instructions, PMP, MMU, cache or predictor.
- External 8 MiB SPI PSRAM, UART boot, one-byte UART receive mailbox.
- One-shot countdown timer and GPIO for software-driven Ethernet SPI.
- Target clock 10 MHz; the selected Tiny Tapeout footprint is configured in `info.yaml`.

The optional `EMBEDDED=0` CPU parameter exists only to validate common RV32I datapaths with upstream tests; the ASIC always instantiates the 16-register configuration.

```sh
python3 scripts/build_firmware.py
python3 scripts/test_minimal.py
python3 -m pip install -r test/requirements.txt
(cd test && make -f Makefile.spi && make)
(cd test && make COCOTB_TEST_MODULES=test_kernel)
```

Use a bare-metal GCC toolchain with RV32E/ILP32E libgcc support. The build helper handles older implicit versus newer explicit Zicsr/Zifencei ISA names.

For common-datapath upstream tests:

```sh
python3 scripts/test_minimal.py --upstream \
  --riscv-tests /path/to/riscv-tests --riscv-env /path/to/riscv-test-env/p
```

See [hardware/boot details](docs/info.md) and [verification commands](docs/validation.md). This is an experimental branch, not a tapeout submission. The original ASIC branch remains separate.
