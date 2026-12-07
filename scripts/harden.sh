#!/usr/bin/env bash
# Run inside a shell containing LibreLane 3.0.17 and compatible EDA binaries.
set -euo pipefail
cd "$(dirname "$0")/.."
python3 - <<'CHECK'
import yaml
shape=yaml.safe_load(open('info.yaml'))['project']['tiles']
x,y=map(int,shape.split('x'))
if x*y>18:raise SystemExit(f'{shape} exceeds the 18-tile ceiling')
CHECK
export PDK=sky130A STD_CELL_LIBRARY=sky130_fd_sc_hd
: "${PDK_ROOT:=$PWD/.tools/pdks}"
export PDK_ROOT
if [[ ! -f tt/tt_tool.py ]]; then
    git clone https://github.com/TinyTapeout/tt-support-tools.git tt
    git -C tt checkout 53ac72e47ea11d042505263ca35e0a7683d12a86
fi
python tt/tt_tool.py --create-user-config --pdk sky130A
python tt/tt_tool.py --harden --no-docker --pdk sky130A
# Creates local release artifacts only; it does not submit to a shuttle.
python tt/tt_tool.py --create-png --create-svg --pdk sky130A
