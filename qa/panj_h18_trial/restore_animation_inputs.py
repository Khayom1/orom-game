"""Optional build-machine cache repair. Downloads only the manifest's versioned animation archive.
Use in an isolated OROM checkout before the normal tools/fetch_character.py step.
The asset generator will independently revalidate its inputs again; no pins are changed.
"""
from pathlib import Path
from urllib.request import urlopen
from io import BytesIO
from zipfile import ZipFile
from hashlib import sha256
import argparse,json
arg=argparse.ArgumentParser();arg.add_argument('--game',required=True,type=Path)
root=arg.parse_args().game.resolve()
spec=json.loads((root/'assets/characters/sources.json').read_text())
if spec['conversion']['repository']!='ch-bas/rocketbox-threejs' or spec['conversion']['release']!='v0.1.3':raise SystemExit('Unknown source manifest; do not reuse this recovery recipe')
url='https://github.com/ch-bas/rocketbox-threejs/releases/download/v0.1.3/rocketbox-threejs-animations.zip'
with urlopen(url,timeout=45) as stream: body=stream.read(3*1024*1024+1)
if len(body)>3*1024*1024:raise SystemExit('Unexpected archive size')
cache=root/'.asset-cache/characters';cache.mkdir(parents=True,exist_ok=True)
with ZipFile(BytesIO(body)) as z:
    ready={}
    for row in spec['animations']:
        name=row['file']
        if Path(name).name!=name:raise SystemExit('Invalid manifest filename')
        members=[i for i in z.infolist() if i.filename.split('/')[-1]==name and i.file_size==row['bytes']]
        if len(members)!=1:raise SystemExit('Missing or ambiguous member '+name)
        data=z.read(members[0])
        if sha256(data).hexdigest()!=row['sha256']:raise SystemExit('SHA-256 mismatch for '+name)
        ready[name]=data
    for name,data in ready.items():
        tmp=cache/(name+'.verified.part');tmp.write_bytes(data);tmp.replace(cache/name)
        print('Verified',name,len(data))
