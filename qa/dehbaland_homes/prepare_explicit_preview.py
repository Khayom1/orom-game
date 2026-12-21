"""Create a six-house opt-in export selection in a disposable checkout only.
No APK is built or signed here; do not run in a shared production checkout.
"""
import argparse,json,re,hashlib
from pathlib import Path
p=argparse.ArgumentParser();p.add_argument('--private-checkout',type=Path,required=True);p.add_argument('--write-preview-config',action='store_true');args=p.parse_args()
root=args.private_checkout.resolve();cfg=root/'export_presets.cfg';src=cfg.read_text()
sites=json.loads((root/'world/dehbaland/preview_sites.json').read_text())['sites']
selections=set([s['scene'].removeprefix('res://') for s in sites]+['world/dehbaland/preview_placer.gd','world/dehbaland/preview_sites.json'])
for row in sites:
 # Raw imported GLBs contain their own textures. Do not ship autogen editor source copies.
 folder=root/'assets/panj_housing'/row['house_id']
 for f in folder.iterdir():
  if f.suffix in ('.gd','.tres','.scn','.glb','.gdshader','.gdshaderinc'):
   selections.add(f.relative_to(root).as_posix())
existing=re.search(r'^export_files=PackedStringArray\((.*)\)$',src,re.M)
if not existing:raise SystemExit('No explicit native selection: refusing to change preset')
orig=set(json.loads('['+existing[1]+']'))
new=orig|set('res://'+name for name in selections)
assert len(sites)==6 and len(orig)>=550 and all((root/name).is_file() for name in selections)
print('Added preview-only explicit resources:',len(new-orig),'baseline retained',len(orig))
if args.write_preview_config:
 cfg.write_text(src[:existing.start()]+'export_files=PackedStringArray('+', '.join(json.dumps(path) for path in sorted(new))+')'+src[existing.end():])
