#!/usr/bin/env python3
"""Pin original district art generators and license lineage without network I/O."""
import argparse
import hashlib
import json
from pathlib import Path
ROOT = Path(__file__).resolve().parents[1]
DEST = ROOT / 'assets/rural/manifest.json'
SOURCES = ['game/rural_layout.gd', 'game/rural_world.gd', 'game/orchard_lod.gd', 'game/rural_bridge.gd', 'game/rural_banks.gd',
           'game/world_stream.gd', 'game/settlement.gd', 'game/model.gd', 'game/nature.gd',
           'shaders/rural_terrain.gdshader', 'shaders/terrain.gdshader',
           'shaders/terrain_quality_projection.gdshaderinc',
           'shaders/rural_stream.gdshader', 'shaders/rural_rushes.gdshader',
           'shaders/lake_motion.gdshaderinc', 'shaders/water.gdshader', 'shaders/shore.gdshaderinc',
           'tools/bake_settlements.gd', 'assets/rural/plaster.tres', 'assets/rural/plaster_normal.tres']
def manifest():
    sources = list(SOURCES)
    files = []
    for name in sources:
        data = (ROOT / name).read_bytes()
        files.append({'file': name, 'bytes': len(data), 'sha256': hashlib.sha256(data).hexdigest()})
    return {'version': 1, 'license': 'CC0-1.0', 'license_file': 'assets/rural/LICENSE.txt',
        'source': 'Original OROM authored metre-scale procedural geometry; generator code retains repository license',
        'identity': 'Fictional Tajik-inspired district, not a real surveyed village or photogrammetry',
        'world_bounds_metres': [-768, -24, 1536, 2048],
        'geometry_bake': 'tools/bake_settlements.gd runs in pinned Godot4.6.3 before export; generated assets/rural/baked/manifest.json pins48 meshes and source hashes',
        'materials_reuse': ['assets/surfaces/sources.json', 'assets/visual/asset_manifest.json', 'assets/settlement/manifest.json'],
        'files': files}
p=argparse.ArgumentParser(description=__doc__);p.add_argument('--check',action='store_true');args=p.parse_args()
value=manifest()
if args.check:
    if not DEST.exists() or json.loads(DEST.read_text()) != value: raise SystemExit('Rural provenance differs; inspect and regenerate tools/rural_assets.py')
    print('OROM_RURAL_ASSETS_OK files='+str(len(value['files'])))
else:
    DEST.parent.mkdir(parents=True,exist_ok=True);DEST.write_text(json.dumps(value,ensure_ascii=False,indent=2)+'\n');print('Wrote assets/rural/manifest.json')
