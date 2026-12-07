#!/usr/bin/env python3
"""Test the shipped single-issue ASIC core profile, with memory wait states."""
import argparse, hashlib, json, os, re, subprocess
from pathlib import Path
from toolchain import march
ROOT=Path(__file__).resolve().parent.parent
os.chdir(ROOT)
p=argparse.ArgumentParser(description=__doc__)
p.add_argument('--riscv-tests',type=Path,default=Path('/home/trungbui/riscv-tests'))
p.add_argument('--env',type=Path,default=Path('.tools/riscv-test-env/p'))
p.add_argument('--quick',action='store_true')
p.add_argument('--start',help='Resume at named program')
p.add_argument('--match',default='.*',help='Run program names matching this regular expression')
a=p.parse_args();build=Path('runs/arch');build.mkdir(parents=True,exist_ok=True)
prefix=os.environ.get('RISCV_PREFIX','riscv64-unknown-elf-')
def run(args,timeout=180):
 r=subprocess.run(list(map(str,args)),stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True,timeout=timeout)
 if r.returncode:raise RuntimeError(f'{args}\n{r.stdout}')
 return r.stdout
rtl=sorted(Path('src/cpu').glob('*.v'))
run(['iverilog','-g2012','-s','tb_compressed_core','-o',build/'core','test/arch/compressed/tb_core.sv',*rtl,'src/machine_timer.v'])
results=[]
started=a.start is None
def program(name,source,linker=Path('test/arch/atomic/link.ld'),includes=(),extra=()):
 global started
 if name==a.start:started=True
 if not started or not re.search(a.match,name):return
 asm=build/(name+'.S');asm.write_text(source);elf=build/(name+'.elf')
 run([prefix+'gcc','-march='+march(prefix),'-mabi=ilp32','-nostdlib','-nostartfiles','-Wl,--no-relax',*['-I'+str(i) for i in includes],'-T',linker,asm,'-o',elf])
 symbols={r.split()[-1]:int(r.split()[0],16) for r in run([prefix+'nm',elf]).splitlines() if len(r.split())==3}
 binary=build/(name+'.bin');run([prefix+'objcopy','-O','binary',elf,binary]);data=binary.read_bytes();data+=b'\0'*(-len(data)%4)
 assert len(data)<=0x40000
 image=build/(name+'.hex');image.write_text('\n'.join(f'{int.from_bytes(data[i:i+4],"little"):08x}' for i in range(0,len(data),4))+'\n')
 args=extra(symbols) if callable(extra) else extra
 for seed in ([0] if a.quick else [0,1,7,42]):
  output=run(['vvp',build/'core',f'+mem={image}',f'+tohost={symbols["tohost"]:x}',f'+seed={seed}','+cycles=600000',*args])
  (build/f'{name}.{seed}.log').write_text(output)
  assert 'PASS' in output,output
  detail=output.strip().splitlines()[-1];results.append(dict(name=name,seed=seed,result=detail));print(name,seed,detail,flush=True)
  (build/'progress.json').write_text(json.dumps(results,indent=2)+'\n')
for name in ['mixed','traps']:
 program('compressed_'+name,Path('test/arch/compressed',name+'.S').read_text())
for target in ['fault','fetch_entry']:
 source=Path('test/arch/compressed/fetch_fault.S').read_text().replace('FETCH_TARGET',target)
 program('fetch_'+target,source,extra=lambda symbols:[f'+bad_word={symbols["bad_high"]:x}'])
for name in ['supervisor_roundtrip','context_switch']:
 source=Path('test/arch/machine',name+'.S').read_text()
 if name=='context_switch':source=source.replace('addi t1,t1,2000','li t2,20000\n    add t1,t1,t2').replace('addi t1,t1,600','li t2,20000\n    add t1,t1,t2')
 program(name,source,extra=['+require_sret'] if name=='supervisor_roundtrip' else [])
for pending,cause in [(2,1),(32,5),(512,9)]:
 source=Path('test/arch/machine/supervisor_interrupt.S').read_text().replace('IRQ_PENDING',str(pending)).replace('IRQ_CAUSE',str(0x80000000|cause))
 program('supervisor_interrupt_'+str(pending),source)
for name in ['directed','faults','interrupt','lrsc_interrupt']:
 source=Path('test/arch/atomic',name+'.S').read_text().replace('li a4, 0x40000','li a4, 0')
 program('atomic_'+name,source,includes=[Path('test/arch/atomic')],extra=['+inject=1'] if 'interrupt' in name else [])
assert (a.env/'riscv_test.h').is_file(),'Supply --env pointing at riscv-test-env/p'
for family in ['rv32ui','rv32um','rv32ua','rv32uc','rv32mi']:
 for path in sorted((a.riscv_tests/'isa'/family).glob('*.S')):
  if family=='rv32ui' and path.stem=='ma_data':
   print('SKIP rv32ui-ma_data: requires transparent misaligned emulation; ASIC traps instead',flush=True);continue
  program(family+'-'+path.stem,path.read_text(),a.env/'link.ld',[path.parent,a.env,a.riscv_tests/'isa/macros/scalar'])
assert results,'No programs selected'
(build/('results.json' if a.match=='.*' and a.start is None else 'targeted_results.json')).write_text(json.dumps(dict(runs=results,compiler=run([prefix+'gcc','--version']).splitlines()[0],source_sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest() for f in [*rtl,Path(__file__)]}),indent=2)+'\n')
print('PASS architectural runs:',len(results))
