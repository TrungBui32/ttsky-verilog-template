# Minimal branch tests

From the repository root:

```sh
python3 scripts/build_firmware.py
python3 scripts/test_minimal.py
```

From `test/`, use `make` for full UART boot, `make -f Makefile.spi` for the unchanged PSRAM controller, `make COCOTB_TEST_MODULES=test_kernel` for the C exercise kernel, and `make COCOTB_TEST_MODULES=test_benchmark` for cycle measurement. `GATES=yes make` runs the smoke boot test on the powered gate netlist.

The kernel/benchmark tests preload their image and UART-boot a small jump stub; the smoke test uploads its complete image. Only the smoke test is used as the portable default gate-level test. The kernel's GPIO peer is a test device, and its HTTP transport is paced UART rather than Ethernet.

`test_minimal.py --upstream --riscv-tests PATH --riscv-env PATH` tests common RV32I datapaths using a 32-register simulation profile. The default independent oracle and directed tests use the actual 16-register RV32E configuration.
