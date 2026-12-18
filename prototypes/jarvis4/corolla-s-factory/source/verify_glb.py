"""Detached shape/format evidence, not a similarity or driving test."""
import sys,struct,json,hashlib,math
from pathlib import Path
def need(cond,msg):
    if not cond: raise SystemExit(msg)
p=Path(sys.argv[1]); x=p.read_bytes()
need(len(x)>=20 and x[:4]==b"glTF","GLB signature")
v,n,jlen=struct.unpack_from("<III",x,4)
need(v==2 and n==len(x) and x[16:20]==b"JSON","GLB 2 structure")
g=json.loads(x[20:20+jlen])
nodes=g["nodes"]; lookup={n.get("name",""):n for n in nodes}
pins={}
for key in ("FL","FR","RL","RR"):
    o=lookup.get("WheelStation_"+key)
    s=lookup.get("WheelSpin_"+key)
    need(o is not None and s is not None,"Missing wheel hierarchy "+key)
    need(nodes[o["children"][0]].get("name")=="WheelSpin_"+key or any(nodes[c].get("name")=="WheelSpin_"+key for c in o["children"]),"Wheel parent "+key)
    pin=o.get("translation");need(pin and len(pin)==3 and all(map(math.isfinite,pin)),"Invalid wheel center "+key);pins[key]=pin
for key in ("FL","FR","RL","RR"):
    px,py,pz=pins[key]
    want=0.75819 if key[0]=="F" else 0.76073
    need(abs(px-(-want if key[1]=="L" else want))<.002,"Wheel lateral registration "+key)
    need(abs(py-.31595)<.002,"Wheel vertical registration "+key)
    need(abs(pz-(-1.3005 if key[0]=="F" else 1.3005))<.002,"Wheel longitudinal registration "+key)
ims=g.get("images",[])
for a in ims:need("uri" not in a,"external image dependency")
for n in nodes:need("camera" not in n,"staging camera leaked")
for b in g.get("buffers",[]):need("uri" not in b,"external binary dependency")
for n in nodes:
    need(not any(s in n.get("name","").lower() for s in ("reference_private","10008641", "studio floor")),"private/staging name")
mats=[m.get("name","") for m in g.get("materials",[])]
need(any("ext |" in s.lower() for s in mats),"Missing exterior material")
need(any("cabin" in s.lower() for s in mats),"Missing cabin material")
need("Extensions" not in g,"Unverified external extension")
print(json.dumps({"sha256":hashlib.sha256(x).hexdigest(),"bytes":len(x),"glb":v,"nodes":len(nodes),"distinct_meshes":len(g["meshes"]),"materials":len(mats),"embedded_images":len(ims),"wheel_pivots_gltf_X_right_Y_up_minusZ_front_m":pins,"wheelbase_m":abs(pins["FL"][2]-pins["RL"][2]),"authoring_only":True,"no_measured_similarity_percentage":True},indent=2))
