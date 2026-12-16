"""Independent flat glTF decoder and deterministic wind math for replay."""
from __future__ import annotations
import base64
import json
import math
from pathlib import Path
import struct

PERIOD = 240
PROFILES = {
    "mountain_juniper": (0.15, 3.06, 0.0),
    "sage_scrub": (0.045, 0.48, 0.125),
    "alpine_cushion": (0.012, 0.21, 0.375),
}
SHAPE_NAMES = tuple(f"{name}_{lod}" for name in PROFILES for lod in ("near","far"))
DATA_PREFIX = "data:application/octet-stream;base64,"


def decode(path: Path) -> list[tuple[float, ...]]:
    model=json.loads(path.read_text())
    # Refuse external dependencies and topology diffs rather than approximating.
    if len(model["meshes"])!=1 or len(model["buffers"])!=1:
        raise ValueError("expected one model / one embedded buffer")
    buf=model["buffers"][0]
    if not buf["uri"].startswith(DATA_PREFIX):
        raise ValueError("external or unexpected URI")
    raw=base64.b64decode(buf["uri"][len(DATA_PREFIX):],validate=True)
    if len(raw)!=buf["byteLength"]:
        raise ValueError("embedded buffer size")
    prims=model["meshes"][0]["primitives"]
    if len(prims)!=1 or len(model["materials"])!=1 or prims[0].get("mode",4)!=4 or "indices" in prims[0]:
        raise ValueError("requires one opaque unindexed triangle primitive")
    if model["materials"][0].get("alphaMode","OPAQUE")!="OPAQUE":
        raise ValueError("nonopaque glTF")
    layout=prims[0]["attributes"]
    expected={"POSITION":"VEC3","NORMAL":"VEC3","COLOR_0":"VEC4"}
    if set(layout)!=set(expected):
        raise ValueError("unexpected vertex attributes")
    channels={}
    for name,kind in expected.items():
        arr=model["accessors"][layout[name]]
        if arr["type"]!=kind or arr["componentType"]!=5126 or "sparse" in arr:
            raise ValueError("not contiguous f32 vectors")
        view=model["bufferViews"][arr["bufferView"]]
        values=int(kind[-1]); width=4*values; count=arr["count"]
        start=view.get("byteOffset",0)+arr.get("byteOffset",0)
        end=start+count*width
        if (view.get("buffer",0)!=0 or view.get("byteStride",width)!=width or start%4
                or count<=0 or end>len(raw) or end>view.get("byteOffset",0)+view["byteLength"]):
            raise ValueError("invalid accessor bounds")
        channels[name]=list(struct.iter_unpack("<"+"f"*values,raw[start:end]))
    geometry=[p+n+c for p,n,c in zip(channels["POSITION"],channels["NORMAL"],channels["COLOR_0"],strict=True)]
    if len(geometry)%3 or any(not math.isfinite(v) for row in geometry for v in row):
        raise ValueError("invalid finite triangle data")
    if any(not 0.0<=v<=1.0 for row in geometry for v in row[6:]):
        raise ValueError("invalid normalized vertex paint/weight")
    return geometry


def deformation(row:tuple[float,...],tick:int,species:str):
    amp,height,offset=PROFILES[species]
    weight=max(0.0,min(1.0,row[-1]))
    s=math.sin(math.tau*((tick%PERIOD)/PERIOD+offset))*amp
    d=s*weight*weight
    x,y,z=row[:3]
    nx,ny,nz=row[3:6]
    result=(x+d*0.8,y,z+d*0.6)
    normal=(nx,ny-2*weight*s*min(5,1/height)*(0.8*nx+0.6*nz),nz)
    scale=math.sqrt(sum(f*f for f in normal))
    return result,tuple(f/scale for f in normal)
