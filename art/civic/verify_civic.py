#!/usr/bin/env python3
"""Check produced GLB geometry and Blender renders without Unreal."""
import hashlib, json, math, struct
from pathlib import Path
from PIL import Image, ImageStat
p=Path(__file__).resolve().parent

def verify(name,width,depth,height):
    file=p/(name+".glb")
    b=file.read_bytes()
    ident,v,length,js,tag=struct.unpack_from('<4sIII4s',b)
    assert (ident,v,length,tag)==(b'glTF',2,len(b),b'JSON')
    d=json.loads(b[20:20+js]);assert len(d['meshes'])==1 and len(d['nodes'])==1
    assert not any(k in d for k in ['skins','animations','cameras','extensionsRequired'])
    assert not d["nodes"][0].get("translation"),d["nodes"][0]
    faces=[];tri=0
    for item in d['meshes'][0]['primitives']:
      assert item.get('mode',4)==4
      a=d['accessors'][item['attributes']['POSITION']]
      faces.append((a['min'],a['max']))
      tri+=d['accessors'][item['indices']]['count']//3
    low=[round(min(x[0][i] for x in faces),6) for i in range(3)]
    high=[round(max(x[1][i] for x in faces),6) for i in range(3)]
    dims=[b-a for a,b in zip(low,high)]
    for got,limits in zip(dims,(width,height,depth)):assert limits[0]<=got<=limits[1],(file,dims)
    assert abs(low[1])<.003 and 1200<=tri<39999 and len(d['materials'])>=9
    for a in low+high:assert math.isfinite(a)
    jpeg=Image.open(p/(name+'.jpg')).convert('RGB')
    assert jpeg.size in {(900,600),(1080,690)} and min(ImageStat.Stat(jpeg).stddev)>8
    source=p/(name+'.blend')
    assert source.stat().st_size>20_000 and source.open('rb').read(7)==b'BLENDER'
    return dict(model=name,tris=tri,glb_min=low,glb_max=high,bytes=len(b),sha256=hashlib.sha256(b).hexdigest(),
                materials=len(d['materials']),proof_resolution=jpeg.size)
rows=[verify("panj_market",(35,37),(10,12),(5,7)),verify("panj_school",(27,30),(11,15),(8,10)),
      verify("panj_clinic",(22,24),(15,19),(5,6))]
if (p/'panj_central_hospital.jpg').is_file():
    rows.append(verify('panj_central_hospital',(25,26),(11,14),(10,11)))
(p/'verified.json').write_text(json.dumps(rows,indent=2)+'\n')
for row in rows:print(row)
