#!/usr/bin/env python3
"""Split the hash-pinned credited BMW cabin into original moving wheel and
static body primitives, without duplicating any source vertex bytes.
Only the small re-based steering index buffer is new; existing three bins
are immutable. Run once on the original, identified source edition.
"""
from pathlib import Path
import copy, hashlib, json, struct

ROOT=Path(__file__).resolve().parents[1]/"assets/panj_bmw"
NAME="BMW-M5-CS.gltf"
ORIGINAL="2dc2741d1b82d902d6c35470ce9d00e56cd93722bf69587b00f63b44cb9cb1e3"
PARTS={4:(2707,2596),9:(22761,25016),10:(2390,1683),14:(539,420),17:(586,420)}
CENTER=(-.39513,.82019,-.39251)
INDEX_NAME="BMW-M5-CS-steering-indices.bin"

def digest(s):return hashlib.sha256(s).hexdigest()
def main():
 raw=(ROOT/NAME).read_bytes()
 assert digest(raw)==ORIGINAL,"Unexpected BMW input; do not repeat the split"
 d=json.loads(raw)
 files=[(ROOT/b["uri"]).read_bytes() for b in d["buffers"]]
 manifest=json.loads((ROOT/"BMW-M5-CS.manifest.json").read_text())
 for b,bytes_ in zip(d["buffers"],files):
  entry=next(x for x in manifest["files"] if x["name"]==b["uri"])
  assert len(bytes_)==entry["bytes"] and digest(bytes_)==entry["sha256"]
 wheel=[];new=bytearray()
 for s,(static_n,static_t) in PARTS.items():
  p=d["meshes"][6]["primitives"][s]; wp=copy.deepcopy(p)
  ai=p["indices"];a=d["accessors"][ai];b=d["bufferViews"][a["bufferView"]]
  assert a["componentType"]==5123 and a["type"]=="SCALAR" and not a.get("sparse") and not b.get("byteStride")
  offset=b.get("byteOffset",0)+a.get("byteOffset",0)
  ids=struct.unpack_from("<"+str(a["count"])+"H",files[b["buffer"]],offset)
  prefix=ids[:static_t*3];suffix=ids[static_t*3:]
  assert prefix and suffix and max(prefix)<static_n and min(suffix)==static_n
  assert set(prefix)==set(range(static_n))
  assert set(suffix)==set(range(static_n,max(suffix)+1))
  a["count"]=len(prefix)
  if "min" in a:a["min"]=[min(prefix)]
  if "max" in a:a["max"]=[max(prefix)]
  while len(new)%4:new.append(0)
  rebase=[x-static_n for x in suffix]
  view=len(d["bufferViews"]);d["bufferViews"].append({"buffer":len(files),"byteOffset":len(new),"byteLength":len(rebase)*2,"target":34963})
  new.extend(struct.pack("<"+str(len(rebase))+"H",*rebase))
  wp["indices"]=len(d["accessors"]);d["accessors"].append({"bufferView":view,"componentType":5123,"count":len(rebase),"type":"SCALAR","min":[min(rebase)],"max":[max(rebase)]})
  for key,attr_id in p["attributes"].items():
   attr=d["accessors"][attr_id];tail=copy.deepcopy(attr);v=d["bufferViews"][attr["bufferView"]]
   assert attr["componentType"]==5126 and not attr.get("sparse") and not v.get("byteStride")
   width=int(attr["type"][-1]);n=attr["count"]
   assert n==max(suffix)+1
   tail["byteOffset"]=attr.get("byteOffset",0)+static_n*width*4
   tail["count"]=n-static_n;attr["count"]=static_n
   if key=="POSITION":
    arr=list(struct.iter_unpack("<fff",files[v["buffer"]][v.get("byteOffset",0)+attr.get("byteOffset",0):v.get("byteOffset",0)+attr.get("byteOffset",0)+n*width*4]))
    assert len(arr)==n
    for aa,points in [(attr,arr[:static_n]),(tail,arr[static_n:])]:
     aa["min"]=[min(p[k] for p in points) for k in range(3)]
     aa["max"]=[max(p[k] for p in points) for k in range(3)]
   wp["attributes"][key]=len(d["accessors"]);d["accessors"].append(tail)
  wheel.append(wp)
 assert sum(d["accessors"][p["indices"]]["count"] for p in wheel)==7337*3
 mesh_id=len(d["meshes"]);d["meshes"].append({"name":"BMW_OriginalSteeringMesh","primitives":wheel})
 pivot_id=len(d["nodes"]);d["nodes"].append({"name":"BMW_OriginalSteeringPivot","translation":list(CENTER),"children":[pivot_id+1]})
 d["nodes"].append({"mesh":mesh_id,"name":"BMW_OriginalSteeringAssembly","translation":[-x for x in CENTER]})
 root=next(n for n in d["nodes"] if n["name"]=="CAR_ROOT");root["children"].append(pivot_id)
 d["buffers"].append({"uri":INDEX_NAME,"byteLength":len(new)})
 result=json.dumps(d,separators=(",",":"),ensure_ascii=False).encode()
 manifest["adaptations"]+=" Original steering assembly separated from the stationary dashboard; vertex buffers remain byte-identical, 7337 original triangles, compact re-indexed wheel."
 manifest["steering"]={"pivot":"BMW_OriginalSteeringPivot","axis":[.00013,.392586,.919715],"triangles":7337}
 manifest["files"]=[e for e in manifest["files"] if e["name"]!=NAME]
 manifest["files"].extend([{"name":NAME,"bytes":len(result),"sha256":digest(result)},{"name":INDEX_NAME,"bytes":len(new),"sha256":digest(new)}])
 (ROOT/INDEX_NAME).write_bytes(new)
 (ROOT/NAME).write_bytes(result)
 (ROOT/"BMW-M5-CS.manifest.json").write_text(json.dumps(manifest,indent=2,ensure_ascii=False)+"\n")
 print("BMW original steering triangles=7337; index bytes=",len(new),"source bytes added=",len(result)-len(raw))
if __name__=="__main__":main()
