"""Check exported mesh/image closure and the no-change guarantee for the source blend."""
import hashlib,json,struct,sys
from pathlib import Path
P=Path(sys.argv[1]);src=Path(sys.argv[2]);h=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
qa=json.loads((P/'courtyards_QA.json').read_text())
p=P/'Panj_Rudaki_Courtyards.glb';b=p.read_bytes()
ident,ver,length,J,kind=struct.unpack_from('<4sIII4s',b)
assert (ident,ver,length,kind)==(b'glTF',2,len(b),b'JSON')
head=json.loads(b[20:20+J])
assert len(head['meshes'])==qa['objects']==4
assert not {'cameras','skins','animations'}.intersection(head)
assert all(i.get('bufferView') is not None and 'uri' not in i for i in head.get('images',[]))
assert len(head.get('images',[]))>=4
assert all('uri' not in i for i in head.get('buffers',[]))
T=0
for m in head['meshes']:
    for q in m['primitives']:
        assert q.get('mode',4)==4
        T+=head['accessors'][q['indices']]['count']//3
assert T==qa['triangles'] and T<=66_000
assert h(src)==qa['source_blend_sha256']
assert h(P/'Panj-Independent.blend')==qa['output_blend_sha256']
assert h(p)==qa['overlay_sha256']
assert qa['rays_actual_road_walk_and_buildings']>=150
assert qa['output_free_walk_width_to_nearest_authored_yard_m']>=.20
assert all(i['gate_clear_m']>=1.5 for i in qa['planned_exterior_yards'])
print('PASS four static meshes and',len(head["images"]),'embedded tile images,',T,
      'triangles; source and exports hash-verified, no external assets',len(b),h(p))
print('Footprint attempts accepted:',qa["accepted_footprints"],'built/remaining:',qa['counts'])
if qa['preflight_rejections']:print("Dropped/rejected footprints:",[(a[0],a[1]) for a in qa['preflight_rejections']])
