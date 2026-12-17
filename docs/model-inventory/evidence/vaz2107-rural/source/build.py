#!/usr/bin/env python3
from pathlib import Path
from sys import argv
from json import dumps
from body import build,wheel
root=Path(argv[1]);root.mkdir(parents=True,exist_ok=True)
meta={}
for name,func in [('body',build),('wheel',wheel)]:
    for suffix in ['near','far']:
        k=name+'_'+suffix
        meta[k]=func(root/(k+'.glb'),suffix=='near')
(root/"manifest.json").write_text(dumps(meta,indent=2)+chr(10))
print(dumps(meta,indent=2))
