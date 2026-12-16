"""Replays image and static clearance evidence; never starts Godot or builds APKs."""
from collections import Counter
import hashlib
import json
from pathlib import Path
import struct
import sys
from tempfile import TemporaryDirectory

import numpy as np
from PIL import Image, ImageDraw, ImageFont
import build

def check_file(path,row):
 raw=path.read_bytes()
 assert len(raw)==row["bytes"] and hashlib.sha256(raw).hexdigest()==row["sha256"]
 assert struct.unpack_from("<4sII",raw)==(b"glTF",2,len(raw))
 length,kind=struct.unpack_from("<I4s",raw,12)
 doc=json.loads(raw[20:20+length]); assert kind==b"JSON"
 n,kind=struct.unpack_from("<I4s",raw,20+length)
 assert kind==b"BIN\0" and len(raw)==28+length+n and n==doc["buffers"][0]["byteLength"]
 assert len(doc["buffers"])==1 and all("uri" not in z for z in doc["buffers"])
 assert not any(z in doc for z in ("images","animations","extensionsRequired"))
 for a in doc["accessors"]:
  view=doc["bufferViews"][a["bufferView"]]
  assert view["byteOffset"]%4==0 and view["byteOffset"]+view["byteLength"]<=n
  if a["componentType"]==5126:
   x=np.frombuffer(raw,dtype="<f4",count=a["count"]*3,offset=28+length+view["byteOffset"]).reshape(-1,3)
   assert np.isfinite(x).all()
   if "min" in a:assert np.allclose(x.min(0),a["min"]) and np.allclose(x.max(0),a["max"])
   else:assert np.allclose(np.linalg.norm(x,axis=1),1)
 ps=[p for m in doc["meshes"] for p in m["primitives"]]
 tris=sum(doc["accessors"][p["attributes"]["POSITION"]]["count"]//3 for p in ps)
 assert all("translation" not in q and "rotation" not in q and "scale" not in q for q in doc["nodes"])
 assert tris==row["triangles"] and len(ps)==row["primitive_count"] and len(doc["materials"])==1
 return tris

def overlaps(x,z,b,r):
 dx=max(b["min"][0]-x,0,x-b["max"][0]);dz=max(b["min"][2]-z,0,z-b["max"][2])
 return dx*dx+dz*dz<r*r
def check_routes(c):
 # Static conservative 0.32 m capsule cross-section and 1.90 m headroom.
 # Every route segment is sampled at 20 mm or less, not an NPC/nav test.
 r=.32; samples=0; open_boxes=[b for b in c["proxy_boxes"] if b["kind"]!="walkable_floor"
     and b["min"][1]<1.90 and b["max"][1]>.001]
 for route in c["route_segments"]:
  for p,q in zip(route,route[1:]):
   N=max(1,int(np.ceil(np.linalg.norm(np.subtract(q,p))/.02)))
   for i in range(N+1):
    x,_,z=np.asarray(p)+(np.asarray(q)-p)*i/N
    assert not any(overlaps(x,z,b,r) for b in open_boxes),(c["label_tg"],tuple((x,z)),p,q)
    samples+=1
 for d in c["entrances"]:
  assert d["width_m"]>=.90 and (d["height_m"] is None or d["height_m"]>=2.1)
 return samples

def view(m,cam,cut,wh):
 W,H=wh;canvas=np.full((H,W,3),(227,219,199),dtype=np.uint8);depth=np.full((H,W),-1e9)
 camera=np.array(cam,dtype=float);camera/=np.linalg.norm(camera)
 side=np.cross([0,1,0],camera);side/=np.linalg.norm(side);up=np.cross(camera,side)
 allp=np.array([v for p,c,g in m.faces for v in p]);new=allp@np.array([side,up,camera]).T
 lo=np.min(new[:,:2],axis=0);hi=np.max(new[:,:2],axis=0)
 zoom=min((W-22)/(hi[0]-lo[0]),(H-31)/(hi[1]-lo[1]));ctr=(lo+hi)/2
 sun=np.array([-.35,.8,.48]);sun/=np.linalg.norm(sun)
 for p,c,g in m.faces:
  if cut and g=="roof":continue
  a=np.asarray(p);proj=a@np.array([side,up,camera]).T
  projected=(proj[:,:2]-ctr)*[zoom,-zoom]+[W/2,H/2]
  lx,ly=np.maximum(np.floor(projected.min(0)).astype(int),0)
  hx,hy=np.minimum(np.ceil(projected.max(0)).astype(int),[W-1,H-1])
  if lx>=hx or ly>=hy:continue
  (x0,y0),(x1,y1),(x2,y2)=projected
  den=(y1-y2)*(x0-x2)+(x2-x1)*(y0-y2)
  if abs(den)<1.e-8:continue
  ys,xs=np.mgrid[ly:hy+1,lx:hx+1];xs=xs+.5;ys=ys+.5
  u=((y1-y2)*(xs-x2)+(x2-x1)*(ys-y2))/den;v=((y2-y0)*(xs-x2)+(x0-x2)*(ys-y2))/den;w=1.-u-v
  z=u*proj[0,2]+v*proj[1,2]+w*proj[2,2]
  dz=depth[ly:hy+1,lx:hx+1];fill=(u>=-1e-8)&(v>=-1e-8)&(w>=-1e-8)&(z>dz)
  n=np.asarray(build.norm(*a)); shade=.65+.33*max(0,n@sun)+.08*abs(n@camera)
  col=np.minimum(np.asarray(c)*shade*255,255).astype(np.uint8)
  dz[fill]=z[fill];canvas[ly:hy+1,lx:hx+1][fill]=col
 return Image.fromarray(canvas)
def sheet(out):
 W,H=385,261
 final=Image.new("RGB",(W*3+48,(H+42)*3+46),(241,234,213))
 draw=ImageDraw.Draw(final); font=ImageFont.truetype("DejaVuSans.ttf",16)
 draw.text((12,8),"OROM / Ҳавлиҳои Панҷ   •   Original low-valley compound studies",font=font,fill=(48,58,44))
 for j,(k,v) in enumerate(build.CONCEPTS.items()):
  for i,(caption,cam,cut,far) in enumerate((("Наздик / near",[9,6,11],False,False),("Дур / far",[9,6,11],False,True),("Намои бурида / cutaway",[4,9,5],True,False))):
   x,y=12+i*(W+12),46+j*(H+42)
   final.paste(view(build.make(k,far),cam,cut,(W,H)),(x,y));draw.text((x,y+H+6),v[0]+"  •  "+caption,font=font,fill=(48,58,44))
 final.save(out/"courtyards.webp",format="WEBP",quality=88,method=6)
def main(out,render):
 doc=json.loads((out/"inventory.json").read_text())
 c=doc["compounds"];result={}
 assert len(c)==3 and len({tuple(x["lot_m"]) for x in c.values()})==3
 for name,x in c.items():
  n,f=(check_file(out/x[t]["file"],x[t]) for t in ("near","far"))
  assert f<n and n<=2700 and f<=950
  assert x["near_aabb_m"]==x["far_aabb_m"]
  assert x["near"]["primitive_count"]<=4 and x["far"]["primitive_count"]==1
  result[name]={"near":n,"far":f,"entrances":len(x["entrances"]),"proxies":len(x["proxy_boxes"]),
           "capsule_sweep_samples":check_routes(x)}
 # Treatment must detect both a blocked opening and a substituted mesh.
 trial=json.loads(json.dumps(c["gil_i_safed"])); px,_,pz=trial["route_segments"][0][1]
 trial["proxy_boxes"].append(dict(min=[px-.3,0,pz-.2],max=[px+.3,1.9,pz+.2],kind="negative_test"))
 try: check_routes(trial)
 except AssertionError:pass
 else:raise AssertionError("injected wall went undetected")
 try: check_file(out/c["gil_i_safed"]["far"]["file"],c["gil_i_safed"]["near"])
 except AssertionError:pass
 else:raise AssertionError("substituted tier went undetected")
 with TemporaryDirectory() as tmp:
  q=Path(tmp);build.run(q)
  for f in q.iterdir():assert f.read_bytes()==(out/f.name).read_bytes(),f.name
 if render:sheet(out)
 result["replay"]={"byte_identical_generated_outputs":7,"negative_tests":2,
        "runtime":"NOT_TESTED","apk":"NOT_AUTHORIZED"}
 print(json.dumps(result,ensure_ascii=False,indent=2))
if __name__=="__main__":main(Path(sys.argv[1]),"--render" in sys.argv)
