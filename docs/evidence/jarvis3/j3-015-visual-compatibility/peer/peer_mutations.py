"""Rejection tests for peer_geometry.py. Never modify the supplied source tree."""
import json,base64,tempfile,sys
from pathlib import Path
import numpy as np
from peer_geometry import geometry

def patched(path,mode):
    scene=json.loads(path.read_bytes())
    uri=scene["buffers"][0]["uri"]
    prefix,payload=uri.split(",",1)
    buf=bytearray(base64.b64decode(payload))
    tri=scene["meshes"][0]["primitives"][-1]
    def writable(name):
        accessor=scene["accessors"][tri["attributes"][name]]
        view=scene["bufferViews"][accessor["bufferView"]]
        return np.ndarray((accessor["count"],4 if name=="COLOR_0" else 3),dtype="<f4",buffer=buf,offset=view.get("byteOffset",0)+accessor.get("byteOffset",0))
    if mode=="external_uri":
        scene["buffers"][0]["uri"]="../unapproved.bin"
        return scene
    if mode=="transparent": scene["materials"][0]["alphaMode"]="BLEND"
    if mode=="inward":
        for name in ("POSITION","NORMAL","COLOR_0"):
            x=writable(name).reshape(-1,3,4 if name=="COLOR_0" else 3)
            x[:]=x[:,[0,2,1],:]
            if name=="NORMAL": x*=-1
    if mode=="invalid_wind": writable("COLOR_0")[:,3]=1.
    if mode=="bad_normal": writable("NORMAL")[0]*=-1.
    if mode=="bad_float": writable("POSITION")[0,1]=float("nan")
    if mode=="textures": scene["textures"]=[{"source":0}]
    if mode=="flatten": writable("POSITION")[1:3]=writable("POSITION")[0]
    scene["buffers"][0]["uri"]=prefix+","+base64.b64encode(buf).decode()
    return scene

def run(parent):
    payloads={}
    for root in parent.glob("j3-0*/"):
        p=root/"assets"/"jarvis3"/root.name
        if not p.is_dir(): p=root
        payloads.update({f.stem:f for f in p.glob("*.gltf")})
    cases=[
        ("earthen_wall_sample","inward","inward component"),
        ("puddle","inward","down-facing water"),
        ("puddle","transparent","material status"),
        ("mountain_juniper_near","invalid_wind","wind ramp"),
        ("blue_door_module","bad_normal","normal agreement"),
        ("split_rail_fence","external_uri","nonembedded URI"),
        ("talus_outcrop_far","bad_float","finite"),
        ("sage_scrub_far","textures","unexpected texture/extension/rig"),
        ("dry","flatten","zero area"),
    ]
    checked=[]
    with tempfile.TemporaryDirectory() as t:
        for stem,reason,expected in cases:
            src=payloads[stem]; dst=Path(t)/src.name
            dst.write_text(json.dumps(patched(src,reason)))
            try:
                geometry(dst,"juniper" in stem or "scrub" in stem)
            except ValueError as e:
                if expected not in str(e): raise
                checked.append([src.name,reason,str(e)])
            else:
                raise ValueError("undetected mutation "+str((stem,reason)))
    print(json.dumps(checked,indent=2))
if __name__=="__main__": run(Path(sys.argv[1]))
