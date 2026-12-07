#!/usr/bin/env python3
"""Rebuild the boot ROM and the pin-level smoke-test fixture."""
from pathlib import Path
from toolchain import march
import os,subprocess,sys
root=Path(__file__).resolve().parent.parent
subprocess.run([sys.executable,root/'scripts/build_boot.py'],check=True)
cc=os.environ.get('RISCV_PREFIX','riscv64-unknown-elf-');out=root/'runs/firmware'
for name in ['smoke','selftest']:
 subprocess.run([cc+'gcc','-march='+march(cc),'-mabi=ilp32','-nostdlib','-nostartfiles','-Wl,--no-relax','-T',root/'firmware/program.ld',root/f'firmware/{name}.S','-o',out/f'{name}.elf'],check=True)
 subprocess.run([cc+'objcopy','-O','binary',out/f'{name}.elf',out/f'{name}.bin'],check=True)
 data=(out/f'{name}.bin').read_bytes()
 (root/f'test/{name}.hex').write_text(data.hex(' ')+'\n')
 print(f'{name}: {len(data)} bytes')
