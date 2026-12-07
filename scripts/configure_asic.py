#!/usr/bin/env python3
"""Generate LibreLane config using the pinned Tiny Tapeout geometry helper."""
import json,os,subprocess,sys
from pathlib import Path
import yaml
ROOT=Path(__file__).resolve().parent.parent
os.chdir(ROOT);sys.path.insert(0,str(ROOT/'tt'))
from librelane_utils import librelane_user_config
p=yaml.safe_load(Path('info.yaml').read_text())['project']
x,y=map(int,p['tiles'].split('x'))
if x*y>18:raise SystemExit(f"{p['tiles']} exceeds the 18-tile ceiling")
expected='53ac72e47ea11d042505263ca35e0a7683d12a86'
revision=subprocess.check_output(['git','-c','safe.directory='+str(ROOT/'tt'),'-C','tt','rev-parse','HEAD'],text=True).strip()
if revision!=expected:raise SystemExit(f'Expected support tools {expected}, found {revision}')
user=librelane_user_config('sky130A',p['tiles'],p['top_module'],['dir::'+s for s in p['source_files']],'dir::../tt/tech/sky130A')
Path('src/user_config.json').write_text(json.dumps(user,indent=2)+'\n')
config={k:v for k,v in json.loads(Path('src/config.json').read_text()).items() if not k.startswith('//')}
config.update(user)
Path('src/config_merged.json').write_text(json.dumps(config,indent=2)+'\n')
print(f"Configured {p['tiles']} ({x*y} tiles), top={p['top_module']}")
