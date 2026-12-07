#!/usr/bin/env bash
# Use inside hpretl/iic-osic-tools:2026.07 (Linux x86-64).
set -euo pipefail
cd "$(dirname "$0")/.."
unset PYTHONPATH
mkdir -p .tools
if [[ ! -f tt/tt_tool.py ]]; then
    git clone https://github.com/TinyTapeout/tt-support-tools.git tt
    git -C tt checkout 53ac72e47ea11d042505263ca35e0a7683d12a86
fi
python3 -m venv --system-site-packages .tools/venv
.tools/venv/bin/python -m pip install 'librelane==3.0.17' -r tt/requirements.txt -r test/requirements.txt
