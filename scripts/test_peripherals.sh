#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p runs/peripherals
iverilog -g2012 -s tb_peripherals -o runs/peripherals/bridge test/minimal/tb_peripherals.sv src/minimal_soc.v src/boot_rom.v
vvp runs/peripherals/bridge
iverilog -g2012 -s tb_uart_min -o runs/peripherals/uart test/minimal/tb_uart.sv src/uart_min.v
vvp runs/peripherals/uart
