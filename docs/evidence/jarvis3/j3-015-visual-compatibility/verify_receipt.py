from pathlib import Path
import json,hashlib
def do_sha(p):
 return hashlib.sha256(p.read_bytes()).hexdigest()
run=Path(Path('latest.txt').read_text().strip())
raw=json.loads((run/'receipt.json').read_text())
totals={}
assert len(raw['packages'])==7
for row in raw['packages']:
 assert row['ok'] is True and row['receipt']['errors']==[]
 slug=row['receipt']['scope']
 root=Path('../out')/slug/'assets'/'jarvis3'/slug
 assert do_sha(root/'manifest.json')==row['receipt']['manifest_sha256'],slug
 actual={f.name:do_sha(f) for f in root.iterdir() if f.suffix in {'.gltf','.tres','.tscn'}}
 assert row['payload_sha256']==actual,slug
 for k,v in row['receipt']['stats'].items(): totals[k]=totals.get(k,0)+v
 totals['payloads']=totals.get('payloads',0)+len(actual)
raw['totals']=totals
print(totals)
Path('target_receipt.json').write_text(json.dumps(raw,sort_keys=True,indent=2)+'\n')
print(do_sha(Path('target_receipt.json')))
