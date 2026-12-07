# Verification of the minimal branch

Build firmware with RV32E/ILP32E GCC and matching software-arithmetic libgcc. `scripts/build_firmware.py` regenerates the boot ROM and committed hexadecimal simulation fixtures.

`python3 scripts/test_minimal.py` compares actual retired RV32E instructions against an independent Python ISA/memory model, with random memory backpressure. It also tests illegal high-register encodings, absent extensions/CSRs, CSR operations, synchronous traps, precise software/timer/external interrupts and MRET. With `--upstream`, it additionally validates common RV32I datapaths using the optional 32-register simulation profile. Those upstream results must not be described as RV32E ABI tests.

Pin-level tests are `make`, `make -f Makefile.spi`, `make COCOTB_TEST_MODULES=test_kernel` and `make COCOTB_TEST_MODULES=test_benchmark` from `test/`. The benchmark uses one identical RV32E binary on both CPU variants, the same 10 MHz clock, PSRAM model and GPIO timing markers. It exercises loads/stores and rotate/checksum arithmetic; it is not a general CPU performance score.

The exercise kernel test uses an actual UART booted jump stub and preloads the larger image into the PSRAM model. GPIO SPI uses a byte-level test device. HTTP is transported over a paced UART, not Ethernet. The ordinary boot test uploads its entire smoke image and checks invalid checksum/length recovery, readback, execution, warm reset and pad release.

Physical implementation uses the same pinned SKY130A PDK, ordinary minimum-drive cell policy and official `ghcr.io/librelane/librelane:3.0.17` image as the baseline. `scripts/harden.sh` runs the flow; `scripts/verify_layout.py --run runs/wokwi` runs official precheck and functional gate simulation after a complete layout exists. Detailed-route DRC, LVS and extracted setup/hold STA determine physical validity. Global-route congestion is only a coarse guide and does not waive final DRC.

Experimental measurements and logs live in ignored local `runs/` directories; they are reported separately rather than placed in the README. No remote push or tapeout submission is part of these scripts.
