# Tests

`make` runs the pin-level UART/SPI boot regression using the committed smoke fixture. It checks invalid length/checksum recovery, RAM readback, execution from PSRAM, warm restart and pad release while disabled. `make -f Makefile.spi` runs 230 controller requests with byte/halfword/word data, address boundaries and response backpressure.

`PROGRAM_BIN=../runs/firmware/selftest.bin make` uploads the larger integration test. `GATES=yes make` uses `gate_level_netlist.v` and the SKY130 standard-cell models under `PDK_ROOT`.

From the repository root:

```sh
bash scripts/test_units.sh
python3 scripts/test_rvc.py
bash scripts/prove_pmp.sh
python3 scripts/test_arch.py --riscv-tests /path/to/riscv-tests --env /path/to/riscv-test-env/p
```

The architectural bench selects the exact ASIC core parameters and supplies a fast test memory, real CLINT timer, memory faults and four wait-state seeds. It does not model external SPI latency; the pin-level tests cover that interface. `rv32ui-ma_data` is skipped because the ASIC traps misaligned data accesses. The machine-mode misaligned-trap tests are still run.

Fixtures under `arch/` derive from the original processor repository at the baseline recorded in `docs/porting.md`. The interrupt tests initialize their own registers rather than depending on FPGA register initialization. Tests do not count timeout or unexercised interrupt cases as passes.
