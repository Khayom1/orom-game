"""Verify raw transport resources BEFORE adding QA sources. Godot 4.6 PCK v3."""
from __future__ import annotations
import argparse
import hashlib
import re
import struct
from pathlib import Path, PurePosixPath
from dataclasses import dataclass

@dataclass(frozen=True)
class Location:
    position: int
    length: int
    digest: bytes

def directory(f, size):
    magic, version, _major, _minor, _patch, flags, files, toc = struct.unpack('<4sIIIIIQQ', f.read(40))
    if (magic, version, flags) != (b'GDPC', 3, 2) or not 40 <= files < toc < size:
        raise ValueError('Not a supported, unencrypted standalone Godot 4.6 PCK v3')
    f.seek(toc)
    table = {}
    for _ in range(struct.unpack('<I', f.read(4))[0]):
        n = struct.unpack('<I', f.read(4))[0]
        if not 0 < n < 16384: raise ValueError('Invalid packed path')
        name = f.read(n).rstrip(b'\0 ').decode()
        off, length, digest, flags = struct.unpack('<QQ16sI', f.read(36))
        if flags or name in table or files + off + length > toc:
            raise ValueError('Invalid pack entry: ' + name)
        table[name] = Location(files + off, length, digest)
    return table

def raw(f, loc):
    f.seek(loc.position)
    b = f.read(loc.length)
    if len(b) != loc.length or hashlib.md5(b).digest() != loc.digest:
        raise ValueError('Pack entry corrupted')
    return b

def check(source: Path, pck: Path):
    active = ['panj_market_taxi.gd','panj_service_car.gd','panj_service_skin.gd','room_service_fleet.gd',
              'regional_traffic.gd','regional_traffic_car.gd','regional_traffic_day.gd','regional_traffic_route.gd',
              'regional_traffic_visibility.gd','room_road_support.gd','room_road_traffic.gd','transit_visual_retire.gd']
    scripts = ['game/yozgand/' + s for s in active]
    # Check the native road which transport actually drives over, even if its
    # newly introduced relative script isn't itself in the hand-curated preset.
    scripts += ['assets/yozgand_real/streets.gd']
    roots = set(scripts)
    preload = re.compile(r'''\bpreload\(\s*["']([^"']+)["']\s*\)''')
    for s in scripts:
        for path in preload.findall((source/s).read_text()):
            dst = path[6:] if path.startswith('res://') else str(PurePosixPath(s).parent/path)
            roots.add(dst)
    exact = ['assets/panj_service_bodies/' + car + '_' + lod + '.scn' for car in ('clinic','market') for lod in ('near','far')]
    exact += ['assets/yozgand_fleet/' + car + '_lod' + lod + '.orom' for car in ('astra','corolla') for lod in ('1','2')]
    missing = []; altered = []
    with pck.open('rb') as f:
        table = directory(f, pck.stat().st_size)
        for path in sorted(roots):
            if path in table: continue
            imp = table.get(path+'.import')
            if imp:
                targets = re.findall(r'^path(?:\.[^=]+)?="res://([^"]+)"', raw(f,imp).decode(), re.M)
                if any(t in table for t in targets): continue
            remap = table.get(path+'.remap')
            if remap:
                m = re.search(r'path="res://([^"]+)"', raw(f,remap).decode())
                if m and m[1] in table: continue
            missing.append(path)
        for path in exact:
            if path not in table: missing.append(path)
            elif (source/path).read_bytes() != raw(f,table[path]): altered.append(path)
    print(f'RAW_TRANSPORT_PCK unique_contracts={len(roots)+len(exact)} missing={len(missing)} content_mismatch={len(altered)}')
    for path in missing: print('MISSING',path)
    for path in altered: print('DIFFERENT',path)
    return 1 if missing or altered else 0

if __name__ == '__main__':
    a=argparse.ArgumentParser(description=__doc__)
    a.add_argument('pck',type=Path);a.add_argument('--source',type=Path,default=Path(__file__).resolve().parents[2]);o=a.parse_args()
    raise SystemExit(check(o.source,o.pck))
