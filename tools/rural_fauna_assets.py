#!/usr/bin/env python3
"""Verify the actual original goat, its skin and the complete authoring recipe."""
import argparse
import hashlib
import json
import struct
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
TARGET=ROOT/'assets/rural_fauna/provenance.json'
ASSETS=['assets/rural_fauna/goat.glb','assets/rural_fauna/manifest.json']
SOURCES=['tools/build_rural_goat.py','tools/rural_fauna_assets.py','assets/rural_fauna/LICENSE.txt','shaders/goat_coat.gdshader','shaders/goat_details.gdshader']
def entry(name):
    raw=(ROOT/name).read_bytes();return {'path':name,'bytes':len(raw),'sha256':hashlib.sha256(raw).hexdigest()}
def main():
    parser=argparse.ArgumentParser();parser.add_argument('--write-manifest',action='store_true');parser.add_argument('--check',action='store_true');args=parser.parse_args()
    if args.write_manifest:
        data={'creator':'OROM project','asset_license':'CC0-1.0','originality':'Original goat anatomy, vertex coat markings and15-bone rig; no downloaded asset or recording.',
            'regenerate':['blender --background --python tools/build_rural_goat.py','python3 tools/rural_fauna_assets.py --write-manifest'],
            'limits':'Rebuilt assets need new hashes, native inspection and animation tests. Cross-version Blender byte identity is not promised.',
            'assets':[entry(p) for p in ASSETS],'sources':[entry(p) for p in SOURCES]}
        TARGET.write_text(json.dumps(data,indent=2)+'\n')
    proof=json.loads(TARGET.read_text());assert [p['path'] for p in proof['assets']]==ASSETS;assert [p['path'] for p in proof['sources']]==SOURCES
    for expected in proof['assets']+proof['sources']:assert entry(expected['path'])==expected,expected['path']
    raw=(ROOT/ASSETS[0]).read_bytes();magic,version,size=struct.unpack_from('<III',raw);assert magic==0x46546C67 and version==2 and size==len(raw)
    length,kind=struct.unpack_from('<II',raw,12);assert kind==0x4E4F534A;gltf=json.loads(raw[20:20+length])
    primitives=[p for m in gltf['meshes'] for p in m['primitives']]
    assert len(primitives)==2 and len(gltf['skins'])==1 and len(gltf['skins'][0]['joints'])==15
    for primitive in primitives:
        assert {'POSITION','NORMAL','COLOR_0','JOINTS_0','WEIGHTS_0'}<=primitive['attributes'].keys()
    triangles=sum(gltf['accessors'][p['indices']]['count']//3 for p in primitives)
    manifest=json.loads((ROOT/ASSETS[1]).read_text())
    assert manifest['bytes']==len(raw) and manifest['sha256']==hashlib.sha256(raw).hexdigest()
    assert triangles==manifest['triangles'] and triangles<=14000 and len(raw)<650000
    print(f'OROM_RURAL_FAUNA_ASSETS_OK assets={len(ASSETS)} sources={len(SOURCES)} triangles={triangles} bones=15 surfaces=2')
if __name__=='__main__':main()
