"""Read-only validation of real glTF triangle meshes' authored Panj wind UV1 contract."""
from pathlib import Path
import json
import math
import struct
import sys

def verify(path):
    raw=Path(path).read_bytes()
    if len(raw)<32 or struct.unpack_from("<4sII",raw)!=(b"glTF",2,len(raw)):
        raise ValueError("Expected complete glTF 2.0 GLB")
    size,tag=struct.unpack_from("<I4s",raw,12)
    if tag!=b"JSON": raise ValueError("GLB JSON missing")
    asset=json.loads(raw[20:20+size])
    binary_len,binary_tag=struct.unpack_from("<I4s",raw,20+size)
    if binary_tag!=b"BIN\0":raise ValueError("GLB BIN missing")
    binary=memoryview(raw)[28+size:28+size+binary_len]
    grass_slots=0; roots=0; tips=0; grass_meshes=set()
    for mesh in asset["meshes"]:
        name=mesh["name"]
        if not name.startswith("PanjVeg_Grass_"):continue
        grass_meshes.add(name)
        for p in mesh["primitives"]:
            if "TEXCOORD_1" not in p["attributes"]:
                raise ValueError(name+" lacks weight UV1")
            ac=asset["accessors"][p["attributes"]["TEXCOORD_1"]]
            if not (ac["type"]=="VEC2" and ac["componentType"]==5126 and ac["count"]>=3 and not ac.get("sparse")):
                raise ValueError("Wind needs dense float UVs")
            if any(k not in p["attributes"] for k in ("TEXCOORD_0","POSITION")) or "COLOR_0" in p["attributes"]:
                raise ValueError("Expected BaseUV and position, no vertex-color override")
            view=asset["bufferViews"][ac["bufferView"]]
            start=view.get("byteOffset",0)+ac.get("byteOffset",0)
            stride=view.get("byteStride",8)
            weights=[]
            for i in range(ac["count"]):
                u,v=struct.unpack_from("<2f",binary,start+i*stride)
                if not (math.isfinite(u) and -1e-5<=u<=1.00001 and abs(v)<1e-5):
                    raise ValueError(f"Invalid grass root-to-tip uv1 {u},{v}")
                weights.append(u)
            roots+=sum(w<1e-5 for w in weights)
            tips+=sum(w>.999 for w in weights)
            grass_slots+=1
    if not grass_slots or not roots or not tips:
        raise ValueError("No intact root/tip gradient in targeted grass primitives")
    return {"grass_meshes":len(grass_meshes),"grass_primitives":grass_slots,"root_vertices":roots,
            "tip_vertices":tips,"mesh_names":sorted(grass_meshes)}
if __name__=="__main__":
    print(json.dumps(verify(sys.argv[1]),indent=2))
