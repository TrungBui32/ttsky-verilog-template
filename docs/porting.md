# Porting decisions

The requested complete-design ceiling is **18 tiles**. The selected supported `4x4` footprint uses **16 tiles**. The FPGA source remains in its original repository; this branch is a separate ASIC derivative. No remote push or tapeout submission is part of the local build.

The original core alone mapped to 431058.42 µm² with an unrestricted SKY130 HD library. That excludes the SoC and is only an area estimate. Predictor tables, a four-read/two-write register file, 16-entry PMP logic and parallel arithmetic made the original dual-issue configuration unsuitable for the budget.

The selected derivative keeps RV32IMAC and M/S/U Bare privilege support, and uses:

- Single issue, with the second pipeline explicitly disabled at elaboration.
- No dynamic branch predictor or CSR bypass; hazards stall where required.
- Two programmable PMP entries, with higher slots hardwired OFF/zero.
- Serial 32-bit multiply/divide, typically 33 execution cycles.
- Misaligned traps instead of byte splitting.
- A small combinational boot ROM, two-word instruction buffer and external SPI PSRAM.
- UART, machine timer, software/external interrupts and five GPIO bits.

The no-reset register file preserves architectural x0 and requires software to initialize other registers. Pipeline/control state resets in hardware. The PLL, FPGA memories, DDR2 controller and cache hierarchy are not included.

An unrestricted preliminary core mapping was 171129.13 µm². The first full SoC mapping using the PDK's default synthesis exclusions was 267190.01 µm², too dense for safe routing at the selected footprint. These measurements use different mapping settings and are not a before/after speed claim. Final full-SoC physical results belong in [validation](validation.md).
