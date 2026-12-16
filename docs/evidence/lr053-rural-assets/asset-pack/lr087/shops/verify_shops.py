#!/usr/bin/env python3
"""Dependency-free archive checks. Does not load Godot or trigger CI."""
from pathlib import Path
import hashlib
import json
import struct
import xml.etree.ElementTree as ET
from build_shops import assets

def vec(f, at):
    return struct.unpack_from("<3f", f, at)

def check_glb(file, record):
    assert hashlib.sha256(file).hexdigest()==record["sha256"]
    assert struct.unpack_from("<4sII",file)==(b"glTF",2,len(file))
    jn,tag=struct.unpack_from("<I4s",file,12)
    assert tag==b"JSON" and jn%4==0
    j=json.loads(file[20:20+jn])
    size,tag=struct.unpack_from("<I4s",file,20+jn)
    assert size%4==0 and tag==b"BIN\0" and jn+28+size==len(file)
    dat=file[28+jn:]
    assert "images" not in j and "textures" not in j
    assert len(j["meshes"])==len(j["materials"])==len(j["meshes"][0]["primitives"])==1
    p,n,c,ia=j["accessors"]
    assert p["count"]==n["count"]==c["count"]
    count=p["count"]
    positions=[vec(dat,k*28) for k in range(count)]
    bounds=[[min(p[i] for p in positions) for i in range(3)],
            [max(p[i] for p in positions) for i in range(3)]]
    for vals,tag in zip(bounds,("min","max")):
        assert all(abs(a-b)<2e-6 for a,b in zip(vals,p[tag]))
    i_view=j["bufferViews"][1]
    assert i_view["byteOffset"]==28*count
    idx=struct.unpack_from("<%dH"%ia["count"],dat,i_view["byteOffset"])
    assert ia["count"]%3==0 and max(idx)<count
    for a,b,d in zip(idx[::3],idx[1::3],idx[2::3]):
        u=tuple(y-x for x,y in zip(positions[a],positions[b]))
        v=tuple(y-x for x,y in zip(positions[a],positions[d]))
        cross=(u[1]*v[2]-u[2]*v[1],u[2]*v[0]-u[0]*v[2],u[0]*v[1]-u[1]*v[0])
        assert sum(a*a for a in cross)>1e-12
        for k in (a,b,d):
            n=vec(dat,28*k+12)
            assert abs(sum(x*x for x in n)-1)<2e-6
            assert sum(x*y for x,y in zip(cross,n))>0
    return len(idx)//3,bounds

def overlap_rect(a,b):
    return all(a[i]<b[i+2]-1e-7 and b[i]<a[i+2]-1e-7 for i in (0,1))

def check_routes(rec, leaf):
    q=rec["approach"]
    x,zf=q["straight_path_xz_m"][0]
    xx,zt=q["straight_path_xz_m"][1]
    assert x==xx and zf>zt
    rad=q["target_width_m"]/2
    strip=[x-rad,zt,x+rad,zf]
    def blocked(a):
        return [b["name"] for b in rec["collision_boxes"] if b["max_m"][1]>.123
                and b["min_m"][1]<2.12
                and overlap_rect(a,[b["min_m"][0],b["min_m"][2],b["max_m"][0],b["max_m"][2]])]
    assert not blocked(strip)
    assert not blocked(q["interior_turn_xz_m"])
    w,h=rec["door"]["clear_w_h_m"]
    assert w>=.90 and h>=2.12 and rec["landing"]["width_m"]>=1.50
    radius=max(abs(leaf[0][2]),abs(leaf[1][2]))
    gap=x-rec["door"]["hinge_when_closed_m"][0]-radius
    assert gap>=rad, (gap,rad)
    assert rec["ramp"]["grade"]<=.08333334
    return round(gap-rad,3)

def check(out):
    index=json.loads(out["shop-inventory.json"]); maps=json.loads(out["shop-proxies.json"])
    plate=ET.fromstring(out["shop-plate.svg"])
    assert plate.tag.endswith("svg") and len(plate.findall(".//{*}polygon"))>300
    assert not list(plate.iter("{http://www.w3.org/2000/svg}image"))
    result={}
    for v in ("grocery","general"):
        found={}
        for each in ("near","far","door-leaf"):
            f=f"{v}-{each}.glb"
            found[each]=check_glb(out[f],index["outputs"][f])
        near,far,leaf=tuple(found.values())
        assert near[0]<2000 and far[0]<950 and far[0]/near[0]<.55
        assert all(abs(a-b)<.06 for aa,bb in zip(near[1],far[1]) for a,b in zip(aa,bb))
        result[v]={"triangles_near_far_door":[near[0],far[0],leaf[0]],
                   "nominal_open_pose_extra_clearance_m":check_routes(maps[v],leaf[1])}
    return result

if __name__=="__main__":
    root=Path(__file__).resolve().parent
    actual={n:(root/n).read_bytes() for n in assets()}
    assert actual==assets(),"generated archive is not byte-identical"
    print(json.dumps(check(actual),ensure_ascii=False,sort_keys=True))
