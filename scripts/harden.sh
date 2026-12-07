#!/usr/bin/env bash
# Run inside ghcr.io/librelane/librelane:3.0.17, or its matching Nix shell.
set -euo pipefail
cd "$(dirname "$0")/.."
export PDK=sky130A STD_CELL_LIBRARY=sky130_fd_sc_hd
: "${PDK_ROOT:=$PWD/.tools/pdks}"
export PDK_ROOT
if [[ ! -f tt/tt_tool.py ]]; then
    git clone https://github.com/TinyTapeout/tt-support-tools.git tt
    git -C tt checkout 53ac72e47ea11d042505263ca35e0a7683d12a86
fi
python3 scripts/configure_asic.py
if [[ -d runs/wokwi/final ]]; then
    echo 'runs/wokwi/final already exists; move the previous run before rebuilding.' >&2
    exit 1
fi
mkdir -p runs/wokwi
python3 -m librelane --pdk-root "$PDK_ROOT" --pdk sky130A --scl sky130_fd_sc_hd \
    --run-tag wokwi --force-run-dir runs/wokwi src/config_merged.json
