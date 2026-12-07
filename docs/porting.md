# RISC-V Tiny Tapeout port

This branch prepares an ASIC version of the Superscalar RV32IMAC processor.

## Constraints

- Maximum budget: **18 Tiny Tapeout tiles** for the complete submitted design.
- Select a footprint supported by the selected shuttle; 18 is a ceiling, not a
  claim that an 18-tile shape is available. An 8x2 footprint uses 16 tiles.
- Keep the FPGA implementation separate in its original repository.
- Do not push or submit a tapeout without an explicit user request.

## Starting point

- Processor baseline: `1200e40659ceef75426db2b8292121f0f5b252be`.
- Target template: SKY130A, `ttsky27a` workflow.
- Preliminary core-only SKY130 HD mapping: 56,056 cells, 431,058.4192 um^2.
- This estimate excludes caches, memories, the external-memory adapter and the
  Tiny Tapeout wrapper; it is not a placed-and-routed or timing-verified result.
- The full core requires area reduction to target the supported footprints
  within this budget. Architectural reductions have not yet been selected.

`info.yaml` and `src/project.v` still contain the original 1x1 example. They are
placeholders until the ASIC architecture and supported footprint are selected.
