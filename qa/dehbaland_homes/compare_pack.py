"""Reject if any pre-existing native PCK path is absent or other existing payloads change."""
import argparse, hashlib, json, struct
from pathlib import Path
def sha(file):
 with file.open('rb') as f: return hashlib.file_digest(f,'sha256').hexdigest()
def entries(p):
 out={}
 with p.open('rb') as f:
  h=struct.unpack('<4sIIIIIQQ',f.read(40)); assert h[0]==b'GDPC' and h[1]==3 and h[5]==2
  f.seek(h[7]); n=struct.unpack('<I',f.read(4))[0]
  for _ in range(n):
   width=struct.unpack('<I',f.read(4))[0]; assert 0<width<16384
   name=f.read(width).rstrip(b'\0 ').decode()
   addr,size,ch,flags=struct.unpack('<QQ16sI',f.read(36)); assert not flags and name not in out
   at=f.tell(); f.seek(h[6]+addr); b=f.read(size);f.seek(at)
   assert len(b)==size and hashlib.md5(b).digest()==ch
   out[name]=hashlib.sha256(b).hexdigest()
 return out
ap=argparse.ArgumentParser();ap.add_argument('base',type=Path);ap.add_argument('stage',type=Path)
ap.add_argument('--chart',action='store_true',help='permit only the separately composed zoom-only map script in addition to homes')
args=ap.parse_args();a=entries(args.base);b=entries(args.stage)
changes=sorted(k for k in a.keys()&b.keys() if a[k]!=b[k]); missing=sorted(a.keys()-b.keys())
print(json.dumps({'base_sha256':sha(args.base),'base_bytes':args.base.stat().st_size,'stage_sha256':sha(args.stage),'stage_bytes':args.stage.stat().st_size,'base_entries':len(a),'stage_entries':len(b),'added_entries':len(b.keys()-a.keys()),'unchanged_existing_entries':len(a.keys()&b.keys())-len(changes),'existing_paths_with_changed_payload':changes,'missing':missing},indent=2))
expected=['.godot/uid_cache.bin','game/yozgand/yozgand_real.gdc']
if args.chart:expected.append('game/yozgand/district_minimap.gdc')
assert not missing and changes==sorted(expected), (missing,changes)
assert 'world/dehbaland/house_placer.gdc' in b and 'world/dehbaland/house_sites.json' in b
