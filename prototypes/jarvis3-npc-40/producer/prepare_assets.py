"""Allowlisted CC0 data only. No upstream script is executed or installed."""
import argparse
from hashlib import sha256
import json
from pathlib import Path
from tempfile import TemporaryDirectory
from urllib.parse import urlsplit
from urllib.request import urlopen
import zipfile

ROOT=Path(__file__).resolve().parent

def checksum(p):
    h=sha256()
    with p.open('rb') as f:
        for block in iter(lambda:f.read(1048576),b''):
            h.update(block)
    return h.hexdigest()

def prepare(package,cache,network):
    path=cache/package['cache_name']
    url=package['source']
    parts=urlsplit(url)
    if parts.scheme!='https' or parts.hostname not in ('codeload.github.com','files.makehumancommunity.org'):
        raise ValueError('Unexpected host')
    if not path.is_file():
        if not network:
            raise SystemExit(f"Missing pinned input {path}; supply it or explicitly enable --download")
        cache.mkdir(exist_ok=True,parents=True)
        with TemporaryDirectory(dir=cache) as d:
            tmp=Path(d)/'archive'
            with urlopen(url,timeout=120) as src,tmp.open('wb') as f:
                size=0
                for block in iter(lambda:src.read(1048576),b''):
                    size+=len(block)
                    if size>400*1024**2:raise ValueError('Archive larger than expected')
                    f.write(block)
            if checksum(tmp)!=package['sha256']:raise ValueError('Updated archive: '+url)
            tmp.replace(path)
    if checksum(path)!=package['sha256']:raise ValueError('Archive checksum: '+path.name)
    with zipfile.ZipFile(path) as z:
        for relative,digest in package['files'].items():
            member=package['prefix']+relative
            target=(ROOT/package['base']/relative).resolve()
            if not target.is_relative_to(ROOT):raise ValueError('Unexpected local output')
            if z.getinfo(member).file_size>20*1024**2:raise ValueError('Unexpected member size')
            data=z.read(member)
            if sha256(data).hexdigest()!=digest:raise ValueError('Data checksum: '+member)
            target.parent.mkdir(parents=True,exist_ok=True)
            if target.exists():
                if checksum(target)!=digest:raise ValueError('Local data differs; use a clean folder: '+str(target))
            else:
                with target.open('xb') as out:out.write(data)
    print(path.name,len(package['files']),'verified data files')

if __name__=='__main__':
    p=argparse.ArgumentParser()
    p.add_argument('--cache',type=Path,default=ROOT/'.asset-cache')
    p.add_argument('--download',action='store_true',help='fetch the five CC0 upstream archives if missing')
    opt=p.parse_args()
    for record in json.loads((ROOT/'inputs.lock.json').read_text()):
        prepare(record,opt.cache,opt.download)
