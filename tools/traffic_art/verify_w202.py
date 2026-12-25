#!/usr/bin/env python3
"""Rebuild deterministically and check authored W202 geometry without a renderer."""
import hashlib,json,math,struct,subprocess,sys,tempfile
from pathlib import Path
TOOL=Path(__file__).resolve().parent
def sh(b):return hashlib.sha256(b).hexdigest()
def verify(path):
 raw=path.read_bytes();magic,ver,n,njson,chunk=struct.unpack_from('<4sIII4s',raw)
 assert magic==b'glTF' and ver==2 and n==len(raw) and chunk==b'JSON'
 gltf=json.loads(raw[20:20+njson]);buf=raw[28+njson:]
 def attr(ix):
  a=gltf['accessors'][ix];view=gltf['bufferViews'][a['bufferView']];k={'VEC2':2,'VEC3':3,'VEC4':4,'SCALAR':1}[a['type']];fmt={5126:'f',5123:'H',5121:'B'}[a['componentType']]
  return list(struct.iter_unpack('<'+fmt*k,buf[view['byteOffset']:view['byteOffset']+view['byteLength']]))
 w={i['name']:i for i in gltf['nodes'] if i['name'].startswith('Wheel')}
 assert len(w)==4 and set(w)=={'WheelFL','WheelFR','WheelRL','WheelRR'} and {i['mesh'] for i in w.values()}=={1}
 body,wheel=gltf['meshes']; tris=0
 for mesh,factor in [(body,1),(wheel,4)]:
  for prim in mesh['primitives']:
   pos=attr(prim['attributes']['POSITION']);nor=attr(prim['attributes']['NORMAL']);idx=[p[0] for p in attr(prim['indices'])]
   assert all(math.isfinite(v) for a in pos for v in a) and max(idx)<len(pos) and len(idx)%3==0
   assert all(.9998 < sum(v*v for v in n) < 1.0002 for n in nor)
   tris+=factor*len(idx)//3
 assert len(gltf['textures'])==1 and len(gltf['materials'])==4
 assert gltf['materials'][1]['pbrMetallicRoughness']['baseColorTexture']['index']==0
 uv=attr(body['primitives'][1]['attributes']['TEXCOORD_0'])
 assert all(0<=x<=1 and 0<=y<=1 for x,y in uv)
 assert sum(y<.5 and x<.5 for x,y in uv)>30 and sum(y<.5 and x>.5 for x,y in uv)>10
 assert sum(y>.7 for x,y in uv)>400
 assert abs(min(x[1] for x in attr(wheel['primitives'][0]['attributes']['POSITION']))+.307)<.00001
 assert abs(w['WheelRL']['translation'][2]-w['WheelFL']['translation'][2]-2.690)<.00001
 return tris,sh(raw)
def main():
 with tempfile.TemporaryDirectory() as ad,tempfile.TemporaryDirectory() as bd:
  a,b=Path(ad),Path(bd)
  for d in (a,b):subprocess.run([sys.executable,'-B',str(TOOL/'build_w202.py'),str(d)],check=True,stdout=subprocess.DEVNULL)
  manifest=json.loads((a/'w202_receipt.json').read_text())
  for lod in manifest['lods']:
   name=manifest['id']+'_'+lod['lod']+'.glb'; left,right=verify(a/name),verify(b/name)
   assert left==right==(lod['triangles'],lod['sha256']);print(name,*left)
  # Inspect the generated inside-only cabin triangles against a conservative flat bound:
  # real rear glass bows OUT and UP beyond the straight inner chord.
  sys.path.insert(0,str(TOOL));sys.argv=[sys.argv[0],ad]
  import build_w202 as g
  m=g.mk(['Trim']);g.cabin(m,True)
  mins=[1.475-(.695/.462)*max(0,y-.897)-z for x,y,z in m['Trim'].pos if y>.897 and z>.5]
  assert len(mins)>50 and min(mins)>.03
  print('rear seating vertices above beltline',len(mins),'minimum aft normal-Z clearance',round(min(mins),4),'m')
if __name__=='__main__':main()
