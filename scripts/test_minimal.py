#!/usr/bin/env python3
"""Independent RV32E execution oracle, architectural traps and optional RV32I tests."""
import argparse,hashlib,json,os,random,struct,subprocess
from toolchain import march
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent;os.chdir(ROOT)
p=argparse.ArgumentParser(description=__doc__);p.add_argument('--upstream',action='store_true');p.add_argument('--riscv-tests',type=Path,default=Path('/home/trungbui/riscv-tests'));p.add_argument('--riscv-env',type=Path,default=Path('/home/trungbui/Superscalar-RV32IM-Processor/sim/build/tt18/work/.tools/riscv-test-env/p'));args=p.parse_args()
build=Path('runs/minimal');build.mkdir(parents=True,exist_ok=True)
cc=os.environ.get('RISCV_PREFIX','riscv64-unknown-elf-')
def run(cmd):
 r=subprocess.run(list(map(str,cmd)),capture_output=True,text=True,timeout=120)
 if r.returncode:raise RuntimeError(str(cmd)+'\n'+r.stdout+r.stderr)
 return r.stdout
for e in [0,1]:run(['iverilog','-g2012','-s','tb_min_core',f'-Ptb_min_core.EMBEDDED={e}','-o',build/f'core{e}','test/minimal/tb_core.sv','src/rv32e_core.v'])
def image(name,blob):
 blob+=b'\0'*(-len(blob)%4);path=build/(name+'.hex');path.write_text('\n'.join(f'{int.from_bytes(blob[i:i+4],"little"):08x}' for i in range(0,len(blob),4))+'\n');return path
mask=0xffffffff
def signed(n):return n-(1<<32) if n>>31 else n
def sext(n,bits):return n-(1<<bits) if n>>(bits-1) else n
def ii(op,rd,f3,rs,imm):return ((imm&4095)<<20)|(rs<<15)|(f3<<12)|(rd<<7)|op
def rr(rd,f,rs,rt,fun=0):return (fun<<25)|(rt<<20)|(rs<<15)|(f<<12)|(rd<<7)|0x33
def branch(rs,rt,f,imm):return ((imm>>12&1)<<31)|((imm>>5&63)<<25)|(rt<<20)|(rs<<15)|(f<<12)|((imm>>1&15)<<8)|((imm>>11&1)<<7)|0x63
def jal(rd,imm):return ((imm>>20&1)<<31)|((imm>>1&1023)<<21)|((imm>>11&1)<<20)|((imm>>12&255)<<12)|(rd<<7)|0x6f
results=[]
for program_seed in [1,17,2026]:
 rng=random.Random(program_seed);code=[];dest=[1,2,*range(4,14),15]
 for rd in range(1,16):code += [(rng.randrange(1<<20)<<12)|(rd<<7)|0x37,ii(0x13,rd,0,rd,rng.randrange(-2048,2048))]
 code += [(0x80020<<12)|(3<<7)|0x37]
 for _ in range(2500):
  rd=rng.choice(dest+[0]);rs=rng.randrange(16);rt=rng.randrange(16);kind=rng.randrange(10)
  if kind<3:
   f=rng.randrange(8);fun=0x20 if f in [0,5] and rng.randrange(2) else 0;code.append(rr(rd,f,rs,rt,fun))
  elif kind<6:
   f=rng.randrange(8);imm=rng.randrange(-2048,2048)
   if f in [1,5]:imm=rng.randrange(32)|(0x400 if f==5 and rng.randrange(2) else 0)
   code.append(ii(0x13,rd,f,rs,imm))
  elif kind==6:
   f=rng.choice([0,1,2,4,5]);offset=rng.randrange(256)*(1<< (f&3));code.append(ii(3,rd,f,3,offset))
  elif kind==7:
   f=rng.randrange(3);offset=rng.randrange(256)*(1<<f)
   code.append(((offset>>5)<<25)|(rt<<20)|(3<<15)|(f<<12)|((offset&31)<<7)|0x23)
  elif kind==8:code.append(branch(rs,rt,rng.choice([0,1,4,5,6,7]),rng.choice([4,8,12])))
  else:code.append(jal(rd,8))
 code += [0x13]*8
 for link in [0,1,14]:code += [(14<<7)|0x17,ii(0x67,link,0,14,12),0x13]
 # Read back every possible modified word, so stores are checked independently.
 for off in range(0,1024,4):code.append(ii(3,5,2,3,off))
 code += [0x0000000f,0x0000100f]+[0x13]*8
 memory=bytearray(0x40000);blob=b''.join(struct.pack('<I',w) for w in code);memory[:len(blob)]=blob
 initial=memory.copy();regs=[0]*16;pc=0x80000000;expected=[]
 while pc<0x80000000+len(blob):
  assert len(expected)<20000,(hex(pc),len(expected))
  word=code[(pc-0x80000000)//4];op=word&127;rd=word>>7&31;f=word>>12&7;rs=word>>15&31;rt=word>>20&31
  a=regs[rs] if op in [0x13,0x33,3,0x23,0x63,0x67] else 0;b=regs[rt] if op in [0x33,0x23,0x63] else 0
  nxt=pc+4;value=None
  if op==0x37:value=word&0xfffff000
  elif op==0x17:value=pc+(word&0xfffff000)
  elif op in [0x13,0x33]:
   x=sext(word>>20,12)&mask if op==0x13 else b;sh=x&31
   if f==0:value=a-x if op==0x33 and word>>30&1 else a+x
   elif f==1:value=a<<sh
   elif f==2:value=int(signed(a)<signed(x))
   elif f==3:value=int(a<x)
   elif f==4:value=a^x
   elif f==5:value=(signed(a) if word>>30&1 else a)>>sh
   elif f==6:value=a|x
   else:value=a&x
  elif op in [3,0x23]:
   imm=sext(word>>20,12) if op==3 else sext((word>>25<<5)|(word>>7&31),12)
   address=(a+imm)&mask;size=1<<(f&3);offset=address-0x80000000
   if op==3:
    value=int.from_bytes(memory[offset:offset+size],'little')
    if f<4:value=sext(value,size*8)
   else:memory[offset:offset+size]=b.to_bytes(4,'little')[:size]
  elif op==0x63:
   imm=sext(((word>>31)<<12)|((word>>7&1)<<11)|((word>>25&63)<<5)|((word>>8&15)<<1),13)
   taken={0:a==b,1:a!=b,4:signed(a)<signed(b),5:signed(a)>=signed(b),6:a<b,7:a>=b}[f]
   if taken:nxt=pc+imm
  elif op==0x6f:
   imm=sext(((word>>31)<<20)|((word>>12&255)<<12)|((word>>20&1)<<11)|((word>>21&1023)<<1),21)
   value=pc+4;nxt=pc+imm
  elif op==0x67:value=pc+4;nxt=(a+sext(word>>20,12))&0xfffffffe
  elif op!=0x0f:raise AssertionError(hex(word))
  writes=value is not None and rd!=0
  if writes:regs[rd]=value&mask
  expected.append((pc,word,int(writes),rd,(value or 0)&mask));pc=nxt
 name='random_'+str(program_seed);path=image(name,bytes(initial))
 for seed in [0,1,7,42]:
  trace=build/f'{name}.{seed}.trace';out=run(['vvp',build/'core1',f'+mem={path}',f'+seed={seed}',f'+stop_retire={len(expected)}',f'+trace={trace}'])
  got=[line.split() for line in trace.read_text().splitlines()];assert len(got)==len(expected)
  for index,(fields,e) in enumerate(zip(got,expected)):
   g=(int(fields[0],16),int(fields[1],16),int(fields[2]),int(fields[3]),int(fields[4],16))
   assert g[:3]==e[:3] and (not e[2] or g[3:]==e[3:]),(name,seed,index,g,e)
  detail=out.strip().splitlines()[-1];results.append(dict(name=name,seed=seed,instructions=len(expected),result=detail));print(name,detail,flush=True)

def program(name,source,embedded=1,includes=(),linker=Path('test/minimal/link.ld'),extra=()):
 asm=build/(name+'.S');asm.write_text(source);elf=build/(name+'.elf')
 run([cc+'gcc','-march='+march(cc,'rv32e' if embedded else 'rv32i'),'-mabi=ilp32e' if embedded else '-mabi=ilp32','-nostdlib','-nostartfiles','-Wl,--no-relax','-T',linker,*['-I'+str(p) for p in includes],asm,'-o',elf])
 syms={r.split()[-1]:int(r.split()[0],16) for r in run([cc+'nm',elf]).splitlines() if len(r.split())==3}
 binary=build/(name+'.bin');run([cc+'objcopy','-O','binary',elf,binary]);path=image(name,binary.read_bytes())
 for seed in [0,1,7,42]:
  out=run(['vvp',build/f'core{embedded}',f'+mem={path}',f'+tohost={syms["tohost"]:x}',f'+seed={seed}',*extra]);assert 'PASS' in out
  detail=out.strip().splitlines()[-1];results.append(dict(name=name,seed=seed,result=detail));print(name,detail,flush=True)
for file in sorted(Path('test/minimal').glob('*.S')):program(file.stem,file.read_text())
for cause in [3,7,11]:
 source=Path('test/minimal/interrupt.fixture').read_text().replace('IRQ_MASK',str(1<<cause)).replace('IRQ_CAUSE',str(0x80000000|cause))
 program('irq_'+str(cause),source,extra=[f'+irq={cause}'])
if args.upstream:
 upstream=args.riscv_tests/'isa';env=args.riscv_env
 assert (upstream/'rv32ui').is_dir() and (env/'riscv_test.h').is_file(),'Supply upstream test/environment paths'
 for path in sorted((upstream/'rv32ui').glob('*.S')):
  if path.stem=='ma_data':continue
  program('rv32i-'+path.stem,path.read_text(),embedded=0,includes=[path.parent,env,upstream/'macros/scalar'],linker=env/'link.ld')
(build/'results.json').write_text(json.dumps(dict(results=results,core_sha256=hashlib.sha256(Path('src/rv32e_core.v').read_bytes()).hexdigest()),indent=2)+'\n')
print('PASS runs:',len(results))
