#!/usr/bin/env python3
"""Rebuild the boot ROM and the pin-level smoke-test fixture."""
from pathlib import Path
from toolchain import march
import os,subprocess,sys
root=Path(__file__).resolve().parent.parent
subprocess.run([sys.executable,root/'scripts/build_boot.py'],check=True)
cc=os.environ.get('RISCV_PREFIX','riscv64-unknown-elf-');out=root/'runs/firmware'
for name in ['smoke']:
 subprocess.run([cc+'gcc','-march='+march(cc),'-mabi=ilp32e','-nostdlib','-nostartfiles','-Wl,--no-relax','-T',root/'firmware/program.ld',root/f'firmware/{name}.S','-o',out/f'{name}.elf'],check=True)
 subprocess.run([cc+'objcopy','-O','binary',out/f'{name}.elf',out/f'{name}.bin'],check=True)
 data=(out/f'{name}.bin').read_bytes()
 (root/f'test/{name}.hex').write_text(data.hex(' ')+'\n')
 print(f'{name}: {len(data)} bytes')

subprocess.run([cc+'gcc','-march='+march(cc),'-mabi=ilp32e','-Os','-msmall-data-limit=0','-nostdlib','-nostartfiles','-ffreestanding','-fno-builtin','-Wl,--no-relax','-T',root/'firmware/kernel.ld',root/'firmware/kernel_start.S',root/'firmware/kernel.c','-lgcc','-o',out/'kernel.elf'],check=True)
subprocess.run([cc+'objcopy','-O','binary',out/'kernel.elf',out/'kernel.bin'],check=True)
(root/'test/kernel.hex').write_text((out/'kernel.bin').read_bytes().hex(' ')+'\n')
print('kernel:',(out/'kernel.bin').stat().st_size,'bytes, software libgcc arithmetic')

# Same RV32E binary can execute on both the original RV32IMAC and minimal core.
words=[i^0x5eed0000 for i in range(32)];answer=0x12345678
for iteration in range(8):
 for i in range(32):
  answer=((answer<<5)|(answer>>27))&0xffffffff
  answer^=(words[i]+iteration)&0xffffffff;words[i]=answer
startup=(root/'firmware/kernel_start.S').read_text().split('.balign 4')[0]
(out/'benchmark_start.S').write_text(startup)
subprocess.run([cc+'gcc','-march='+march(cc),'-mabi=ilp32e','-Os','-msmall-data-limit=0','-nostdlib','-nostartfiles','-ffreestanding','-fno-builtin','-Wl,--no-relax',f'-DBENCH_EXPECTED={answer}u','-T',root/'firmware/kernel.ld',out/'benchmark_start.S',root/'firmware/benchmark.c','-o',out/'benchmark.elf'],check=True)
subprocess.run([cc+'objcopy','-O','binary',out/'benchmark.elf',out/'benchmark.bin'],check=True)
(root/'test/benchmark.hex').write_text((out/'benchmark.bin').read_bytes().hex(' ')+'\n')
print('benchmark:',(out/'benchmark.bin').stat().st_size,'bytes, expected checksum',hex(answer))
