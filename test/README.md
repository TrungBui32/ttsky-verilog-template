# Hardware tests

From the root, run `python3 scripts/build_firmware.py`, `python3 scripts/test_minimal.py` and `bash scripts/test_peripherals.sh`. From `test/`, run `make` for UART boot and `make -f Makefile.spi` for PSRAM. Use `GATES=yes make` with the powered netlist for gate simulation.

The smoke image is a minimal assembly stimulus that sets an output after boot. No OS, web server or application software is tested or developed here.

`test_minimal.py --upstream --riscv-tests PATH --riscv-env PATH` validates common RV32I datapaths using a 32-register simulation profile. The default oracle and directed tests use the actual 16-register RV32E profile.
