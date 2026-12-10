# Verification of the minimal branch

Build firmware with RV32E/ILP32E GCC . `scripts/build_firmware.py` regenerates the boot ROM and committed hexadecimal simulation fixtures.

`python3 scripts/test_minimal.py` compares actual retired RV32E instructions against an independent Python ISA/memory model, with random memory backpressure. It also tests illegal high-register encodings, absent extensions/CSRs, CSR operations, synchronous traps, precise software/timer/external interrupts and MRET. With `--upstream`, it additionally validates common RV32I datapaths using the optional 32-register simulation profile. Those upstream results must not be described as RV32E ABI tests.

Pin-level tests are `make` for UART boot and `make -f Makefile.spi` for PSRAM. `scripts/test_peripherals.sh` tests the memory map, GPIO input/output, timer, UART mailbox and peripheral side effects without an application. The smoke stimulus uploads its entire image and checks checksum/length rejection, readback, execution, warm reset and pad release. Assembly stimuli and the independent instruction oracle exercise hardware; no OS or web application is part of this branch.

Physical implementation uses the same pinned SKY130A PDK, ordinary minimum-drive cell policy and official `ghcr.io/librelane/librelane:3.0.17` image as the baseline. `scripts/harden.sh` runs the flow; `scripts/verify_layout.py --run runs/wokwi` runs official precheck and functional gate simulation after a complete layout exists. Detailed-route DRC, LVS and extracted setup/hold STA determine physical validity. Global-route congestion is only a coarse guide and does not waive final DRC.

Also inspect maximum transition and capacitance checks at every signoff corner. The default flow can finish with warnings for those checks; positive setup/hold slack and a successful precheck do not establish full electrical signoff. Gate simulation uses unit-delay cells rather than back-annotated SDF; extracted STA checks timing separately.

This branch makes setup, hold, maximum transition and maximum capacitance violations fatal at every signoff corner. Physical repair uses the slow/max-RC and fast/min-RC corners, with both design repair and timing repair after global routing. Dedicated delay-buffer cells are excluded from new synthesis/repair choices so hold repair uses ordinary buffers. Additional repair margins leave headroom for routing changes. All nine RC/PVT combinations remain enabled for final extracted STA; clock, I/O constraints and the tile footprint are unchanged.

Slow/max-RC repair uses conservative wire capacitance estimates to account for the gap between global-route estimates and extracted coupling loads. Layer resistance estimates are unchanged. These overrides guide estimated-parasitic optimization; final STA reads SPEFs extracted with the original PDK RCX rules and retains the original electrical limits.

Experimental measurements and logs live in ignored local `runs/` directories; they are reported separately rather than placed in the README. No remote push or tapeout submission is part of these scripts.
