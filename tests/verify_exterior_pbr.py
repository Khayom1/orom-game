from pathlib import Path
import hashlib,json,struct,sys
p=Path(sys.argv[1]);m=json.loads((p/'panj_scene.json').read_text())
scenes={}
for r in m['outputs']:
    b=(p/r['file']).read_bytes();assert hashlib.sha256(b).hexdigest()==r['sha256']
    assert b[:4]==b'glTF' and struct.unpack_from('<I',b,8)[0]==len(b)
    n=struct.unpack_from('<I',b,12)[0];scenes[r['file']]=json.loads(b[20:20+n])
assert len(m['art_directed_civic_sites'])==4
walls=[v for v in scenes['Panj_Buildings.glb']['materials'] if 'plaster' in v['name'].lower()]
walks=scenes['Panj_Curbs.glb']['materials']
for materials in (walls,walks):
    assert materials
    assert all(v.get('normalTexture') and v['pbrMetallicRoughness'].get('baseColorTexture') and v['pbrMetallicRoughness'].get('metallicRoughnessTexture') for v in materials)
assert len(walls)==2 and len(walks)==3
glass=[i for i in scenes['Panj_Exteriors.glb']['materials'] if 'glaz' in i['name'].lower() or 'glass' in i['name'].lower()]
assert len(glass)>=4 and all(not any(i.get('emissiveFactor',[])) for i in glass)
assert m['exterior_details']['exterior_window_artwork']==11819
assert m['exterior_details']['exterior_window_recesses']>1000
assert m['exterior_details']['decorated_mapped_buildings']==671
print('Exterior GLB hashes, wall and sidewalk PBR, non-emissive windows verified:',m['exterior_details'])
