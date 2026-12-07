#!/usr/bin/env python3
"""Run official prechecks and pin-level gate simulation on a completed layout."""
import argparse,json,os,shutil,subprocess,sys
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
os.chdir(ROOT)
p=argparse.ArgumentParser(description=__doc__)
p.add_argument('--run',type=Path,default=Path('runs/wokwi'))
p.add_argument('--pdk-root',type=Path,help='Override the matching PDK location when moving artifacts')
a=p.parse_args();run=a.run.resolve();final=run/'final'
expected='53ac72e47ea11d042505263ca35e0a7683d12a86'
revision=subprocess.check_output(['git','-c','safe.directory='+str(ROOT/'tt'),'-C','tt','rev-parse','HEAD'],text=True).strip()
if revision!=expected:raise SystemExit(f'Expected support tools {expected}, found {revision}')
info=__import__('yaml').safe_load(Path('info.yaml').read_text())
top=info['project']['top_module'];out=ROOT/'runs/release';out.mkdir(parents=True,exist_ok=True)
for area,suffix,dest in [('gds','.gds','.gds'),('lef','.lef','.lef'),('pnl','.pnl.v','.v')]:
 src=final/area/(top+suffix)
 if not src.is_file():raise SystemExit(f'Completed artifact required: {src}')
 shutil.copyfile(src,out/(top+dest))
shutil.copyfile('info.yaml',out/'info.yaml')
resolved=json.loads((run/'resolved.json').read_text())
pdk=a.pdk_root or Path(resolved['PDK_ROOT'])
if not (pdk/resolved['PDK']).is_dir():
 pdk=ROOT/'.tools/pdks/ciel/sky130/versions'/Path(resolved['PDK_ROOT']).name
if not (pdk/resolved['PDK']).is_dir():raise SystemExit('Matching PDK missing; mount the cache or provide --pdk-root')
env=dict(os.environ,PDK=resolved['PDK'],PDK_ROOT=str(pdk))
# The following checks operate locally; they do not submit or upload the design.
with (out/'precheck.log').open('w') as log:
 check=subprocess.run([sys.executable,'precheck.py','--tech','sky130A','--gds',str(out/(top+'.gds'))],cwd=ROOT/'tt/precheck',env=env,stdout=log,stderr=subprocess.STDOUT)
if Path('tt/precheck/reports').is_dir():shutil.copytree('tt/precheck/reports',out/'precheck',dirs_exist_ok=True)
shutil.copyfile(out/(top+'.v'),'test/gate_level_netlist.v')
for stale in [Path('test/results.xml'),out/'gate_level.xml']:
 stale.unlink(missing_ok=True)
with (out/'gate_level.log').open('w') as log:
 gate=subprocess.run(['make','GATES=yes'],cwd='test',env=env,stdout=log,stderr=subprocess.STDOUT)
result=subprocess.run([sys.executable,'-m','cocotb_tools.check_results','test/results.xml']) if gate.returncode==0 else gate
if Path('test/results.xml').is_file():shutil.copyfile('test/results.xml',out/'gate_level.xml')
if check.returncode or gate.returncode or result.returncode:
 raise SystemExit(f'Local validation failed; inspect {out}')
print(f'PASS official precheck and gate-level UART/SPI boot: {out}')
