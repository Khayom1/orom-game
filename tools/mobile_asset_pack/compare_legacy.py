"""Repack already prepared input without network. Compare animation samples bytewise."""
import copy, hashlib, importlib.util, json, sys
from pathlib import Path
from collections import defaultdict

project=Path(sys.argv[1])
out=Path(sys.argv[2])
spec=importlib.util.spec_from_file_location("fetch_character", project/"tools"/"fetch_character.py")
c=importlib.util.module_from_spec(spec);spec.loader.exec_module(c)
report=[]
names=["player","companion","visitor","manizha","kamol","nilufar","firuz"]

def semantic(d,b):
    values={}
    def take(key,i):
        a=d["accessors"][i]
        payload=c.read_accessor(d,b,i)
        values[key]=(a["type"],a["componentType"],payload.shape,payload.dtype.str,hashlib.sha256(payload.tobytes()).hexdigest())
    for i,skin in enumerate(d["skins"]):
        take(("skin",i),skin["inverseBindMatrices"])
    for i,m in enumerate(d["meshes"]):
        for j,p in enumerate(m["primitives"]):
            take(("mesh",i,j,"index"),p["indices"])
            for t,idx in p["attributes"].items():take(("mesh",i,j,t),idx)
            for l,target in enumerate(p.get("targets",[])):
                for t,idx in target.items():take(("morph",i,j,l,t),idx)
    for i,anim in enumerate(d["animations"]):
        for j,ch in enumerate(anim["channels"]):
            p=anim["samplers"][ch["sampler"]]
            for k in ("input","output"):
                take(("channel",i,j,ch["target"]["node"],ch["target"]["path"],p.get("interpolation","LINEAR"),k),p[k])
    return values

for name in names:
    f=project/"assets"/"characters"/(name+".glb")
    d,b=c.load_glb(f)
    normalized=dict((k,copy.deepcopy(d.get(k))) for k in ("nodes","images","textures","materials","scenes"))
    before=semantic(d,b)
    p,a=c.compact(copy.deepcopy(d),b)
    target=out/f.name
    c.save_glb(target,p,a)
    p,a=c.load_glb(target)
    assert semantic(p,a)==before
    assert normalized==dict((k,p.get(k)) for k in normalized)
    row={"model":name,"before":f.stat().st_size,"after":target.stat().st_size,
         "semantic_arrays_preserved":len(before),"accessors_before":len(d["accessors"]),
         "accessors_after":len(p["accessors"]),"clips":len(p["animations"]),
         "sha256":hashlib.sha256(target.read_bytes()).hexdigest()}
    report.append(row)
print(json.dumps(report,indent=2))
