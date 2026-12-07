#!/usr/bin/env bash
# Optional simulation/rendering dependencies inside hpretl/iic-osic-tools:2026.07.
# Physical implementation uses the official LibreLane container (harden.sh).
set -euo pipefail
cd "$(dirname "$0")/.."
unset PYTHONPATH
mkdir -p .tools
if [[ ! -f tt/tt_tool.py ]]; then
    git clone https://github.com/TinyTapeout/tt-support-tools.git tt
    git -C tt checkout 53ac72e47ea11d042505263ca35e0a7683d12a86
fi
python3 -m venv --system-site-packages .tools/venv
.tools/venv/bin/python -m pip install -r tt/requirements.txt -r test/requirements.txt
