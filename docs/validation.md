# Validation

Physical implementation and final regression collection are in progress. A configured footprint is not proof that routing or signoff passes.

## Reproducible configuration

- Source baseline: `TrungBui32/Superscalar-RV32IM-Processor` commit `1200e40659ceef75426db2b8292121f0f5b252be`.
- Footprint: SKY130A `4x4`, 682.64 × 511.36 µm, 349074.79 µm² gross die area; 16 tiles within the 18-tile cap.
- Core profile: `tiny_soc.v`; single issue, two programmable PMP entries, predictor/CSR forwarding/misaligned splitting disabled.
- Tiny Tapeout support tools: `53ac72e47ea11d042505263ca35e0a7683d12a86`.
- LibreLane: 3.0.17; SKY130 PDK: `8afc8346a57fe1ab7934ba5a6056ea8b43078e71`.
- Physical tool image: `ghcr.io/librelane/librelane:3.0.17`, digest `sha256:24640bd645ae992fa22d4a3e18fde10d728763c78fb140184f9975aa6c7d3e5e`. Use this matching toolchain; combining LibreLane 3.0.17 with the newer OpenROAD in `iic-osic-tools:2026.07` fails in Python metric handling.
- Simulation/rendering image: `hpretl/iic-osic-tools:2026.07`. Unset its `PYTHONPATH` before activating the optional venv.
- RISC-V GCC: 10.2.0; Icarus and cocotb 2.1.0 for pin-level simulation.

`src/no_synth.cells` retains the PDK exclusions for special cells, while allowing ordinary minimum-drive combinational cells and flip-flops. LibreLane still applies the unmodified PDK `drc_exclude.cells` during synthesis and physical implementation. This is an area choice; timing and DRC must validate the resulting use of smaller cells.

## Coverage

The committed scripts cover serial arithmetic, atomic decode/execution, interrupt arrival during arithmetic, the two-entry programmable PMP profile, formal equivalence of the PMP prefix refactor, architectural programs with memory wait states, SPI byte ordering/backpressure/address boundaries, and UART boot/checksum/restart through the actual chip pins.

| Check | Result |
|---|---|
| Serial multiply/divide, widths 4/6/8/32 | 370720 checks pass |
| Compressed decoder vs GNU disassembler/assembler | All 49152 compressed encodings pass |
| Atomic decode | 2048 encodings pass |
| Atomic execution unit | 4635 checks pass |
| Interrupts during multiply/divide | 16 scenarios pass |
| PMP prefix refactor | Yosys formal equivalence passes |
| Two programmable PMP entries | Read-zero slots, WARL and locked TOR pass |
| Upstream rv32ui/um/ua/uc/mi | 76 programs × 4 wait-state seeds = 304 runs pass |
| Directed privilege/atomic/context/fetch-fault programs | 13 programs × 4 seeds = 52 runs pass |
| SPI controller through Pmod pins | 230 requests pass |
| Full UART boot, 14-byte smoke image | Length/checksum rejection, execution and warm restart pass |
| Full UART boot, 356-byte self-test | RAM boundary/subword, atomics, arithmetic, traps and FENCE.I pass |
| RTL lint | No latch, combinational-loop, width or multiple-driver errors reported |

Upstream revisions: `riscv-tests` `3df703cd52d5f0d8224e3c50bf03c6cb70efff98`, `riscv-test-env` `a1c373ec89a3500630bafabf406108a8fc568bcc` (unmodified checkouts). The full architectural run and the additional fetch-fault run are recorded separately in local logs.

`rv32ui-ma_data` requires transparent misaligned accesses and is explicitly skipped for this trapping profile. Machine-mode tests for misaligned traps remain applicable. This is regression testing, not an ISA certification claim. Gate-level simulation and physical checks are reported separately when complete.

For a clean checkout, an equivalent local invocation is:

```sh
docker run --rm --entrypoint bash -v "$PWD:/work" -w /work \
  ghcr.io/librelane/librelane:3.0.17 -lc 'bash scripts/harden.sh'
```

This downloads build dependencies and the PDK into ignored local directories. It uses the container for tools and writes only inside this checkout.
