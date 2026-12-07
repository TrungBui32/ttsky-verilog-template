#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p runs/formal
yosys -Q -p 'read_verilog test/formal/pmp_decode_reference.v src/cpu/pmp_decode.v; proc; opt; equiv_make pmp_decode_reference pmp_decode equiv; hierarchy -top equiv; proc; opt; equiv_simple; equiv_status -assert' > runs/formal/pmp.log
