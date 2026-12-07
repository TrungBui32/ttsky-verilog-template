#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p runs/units
for width in 4 6 8 32; do
    iverilog -g2012 -s tb_muldiv -Ptb_muldiv.W="$width" -o "runs/units/muldiv$width" test/arch/muldiv/tb_muldiv.sv src/cpu/muldiv_unit.v
    vvp "runs/units/muldiv$width"
done
for kind in decode unit; do
    iverilog -g2012 -s "tb_atomic_$kind" -o "runs/units/atomic_$kind" "test/arch/atomic/tb_$kind.sv" src/cpu/*.v
    vvp "runs/units/atomic_$kind"
done

iverilog -g2012 -s tb_muldiv_irq -o runs/units/muldiv_irq test/arch/muldiv/tb_muldiv_irq.sv src/cpu/*.v
for mode in 0 1; do
 for slot in 0 1; do
  for stalls in 0 1; do
   for arrival in 0 1; do
    vvp runs/units/muldiv_irq +mode="$mode" +slot="$slot" +stalls="$stalls" +arrival="$arrival"
   done
  done
 done
done
iverilog -g2012 -s tb_pmp2 -o runs/units/pmp2 test/arch/machine/tb_pmp2.sv src/cpu/csr.v
vvp runs/units/pmp2
