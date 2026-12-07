#!/usr/bin/env python3
"""RV32C: independent GNU decoder/encoder oracle and architectural regressions."""
import argparse
import hashlib
import json
import os
from pathlib import Path
from toolchain import march
import re
import subprocess

ROOT=Path(__file__).resolve().parent.parent
os.chdir(ROOT)
p=argparse.ArgumentParser(description=__doc__)
p.add_argument('--build',type=Path,default=Path('runs/rvc'))
p.add_argument('--riscv-tests',type=Path,default=Path('/home/trungbui/riscv-tests'))
p.add_argument('--riscv-env',type=Path,default=Path('/tmp/rv32-riscv-tests-audit/env/p'))
a=p.parse_args();a.build.mkdir(parents=True,exist_ok=True)
cc=os.environ.get('RISCV_PREFIX','riscv64-unknown-elf-')
def command(args):
    r=subprocess.run(list(map(str,args)),text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=120)
    if r.returncode:raise RuntimeError(f'{args}\n{r.stdout}')
    return r.stdout
sources=sorted(set([*Path('src/cpu').glob('*.v'), *Path('test/arch/compressed').glob('*'),
                    Path(__file__), Path('test/arch/machine/supervisor_roundtrip.S'),
                    Path('test/arch/machine/context_switch.S'), Path('src/machine_timer.v')]))
hashes={str(f):hashlib.sha256(f.read_bytes()).hexdigest() for f in sources if f.is_file()}
(a.build/'metadata.json').write_text(json.dumps(dict(
    compiler=command([cc+'gcc','--version']).splitlines()[0],
    riscv_tests=str(a.riscv_tests),riscv_env=str(a.riscv_env),source_sha256=hashes),indent=2)+'\n')
values=[n for n in range(65536) if n&3!=3]
raw=a.build/'compressed.bin';raw.write_bytes(b''.join(n.to_bytes(2,'little')+b'\x01\x00' for n in values))
dump=command([cc+'objdump','-D','-b','binary','-m','riscv:rv32','-M','no-aliases,numeric',raw])
(a.build/'compressed.dump').write_text(dump)
# GNU supplies decoded operands; GNU assembler supplies base instruction bits.
# Only architectural RV32 constraints/HINT interpretations are applied here.
decoded={}
for line in dump.splitlines():
    m=re.match(r'\s*([0-9a-f]+):\s+([0-9a-f]{4})\s+(\S+)(?:\s+(.*))?$',line)
    if m and int(m[1],16)%4==0:decoded[int(m[1],16)]=(m[3],(m[4] or '').split('#')[0].strip())
base=[];positions={};supported=0
for index,c in enumerate(values):
    addr=index*4;name,operands=decoded.get(addr,('', ''))
    args=operands.split(',') if operands else []
    instr=None
    if name in ['c.addi4spn','c.addi16sp']:
        instr='addi '+(','.join(args) if len(args)==3 else f'{args[0]},{args[0]},{args[1]}')
    elif name in ['c.lw','c.lwsp','c.sw','c.swsp']:instr=name[2:4]+' '+operands
    elif name in ['c.addi','c.andi']:instr=f'{name[2:]} {args[0]},{args[0]},{args[1]}'
    elif name=='c.li':instr=f'addi {args[0]},x0,{args[1]}'
    elif name=='c.lui':instr='lui '+operands
    elif name in ['c.slli','c.srli','c.srai','c.slli64','c.srli64','c.srai64']:
        if not (c & 0x1000):
            op=name[2:].replace('64','');shamt='0' if name.endswith('64') else args[1]
            instr=f'{op} {args[0]},{args[0]},{shamt}'
    elif name in ['c.sub','c.xor','c.or','c.and','c.add']:
        instr=f'{name[2:]} {args[0]},{args[0]},{args[1]}'
    elif name=='c.mv':instr=f'add {args[0]},x0,{args[1]}'
    elif name in ['c.j','c.jal']:
        delta=int(args[0],16)-addr
        instr=f'jal {"x1" if name=="c.jal" else "x0"}, .{delta:+d}'
    elif name in ['c.beqz','c.bnez']:
        delta=int(args[1],16)-addr
        instr=f'{"beq" if name=="c.beqz" else "bne"} {args[0]},x0,.{delta:+d}'
    elif name in ['c.jr','c.jalr']:instr=f'jalr {"x1" if name=="c.jalr" else "x0"},0({args[0]})'
    elif name=='c.ebreak':instr='ebreak'
    # Reserved base-C encodings may still be formatted by some binutils versions.
    if c&3==2 and c>>13==2 and ((c>>7)&31)==0:instr=None # LWSP rd=0
    if instr is not None:
        positions[index]=len(base);base.append(instr);supported+=1
asm=a.build/'expanded.S';asm.write_text('.option norvc\n.option norelax\n.text\n'+ '\n'.join(base)+'\n')
command([cc+'gcc','-march=rv32i','-mabi=ilp32','-c',asm,'-o',a.build/'expanded.o'])
# Resolve local PC-relative branch relocations through the linker.
command([cc+'ld','-m','elf32lriscv','-Ttext=0','--no-relax','-o',a.build/'expanded.elf',a.build/'expanded.o'])
command([cc+'objcopy','-O','binary','--only-section=.text',a.build/'expanded.elf',a.build/'expanded.bin'])
data=(a.build/'expanded.bin').read_bytes();assert len(data)==len(base)*4
vectors=[]
for index,c in enumerate(values):
    expected=int.from_bytes(data[positions[index]*4:positions[index]*4+4],'little') if index in positions else 0
    vectors.append(f'{c:04x}{expected:08x}')
(a.build/'vectors.hex').write_text('\n'.join(vectors)+'\n')
command(['iverilog','-g2012','-s','tb_rvc_decode','-o',a.build/'decode','test/arch/compressed/tb_decode.sv','src/cpu/rvc_decode.v'])
print(command(['vvp',a.build/'decode',f'+vectors={a.build/"vectors.hex"}']).strip(),flush=True)
print('GNU-recognized integer/HINT encodings:',supported,flush=True)
