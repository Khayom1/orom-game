"""Tiny authored triangle control. No avatar, vehicle model, textures, or stock assets."""
import base64
import json
import math
import struct

CASES=("rigid","skin_only","morph_only","rig_morph_animation")


def build(case):
    if case not in CASES:
        raise ValueError("fixture case")
    skin=case in ("skin_only","rig_morph_animation")
    morph=case in ("morph_only","rig_morph_animation")
    animation=case=="rig_morph_animation"
    buf=bytearray()
    accessors=[]
    views=[]
    def add(fmt,flat,kind,typecode,n,target=None,bounds=None):
        buf.extend(b"\0"*(-len(buf)%4))
        data=struct.pack("<"+fmt*len(flat),*flat)
        v={"buffer":0,"byteOffset":len(buf),"byteLength":len(data)}
        if target is not None:
            v["target"]=target
        buf.extend(data)
        idx=len(views)
        views.append(v)
        row={"bufferView":idx,"componentType":typecode,"count":n,"type":kind}
        if bounds is not None:
            row.update(min=bounds[0],max=bounds[1])
        accessors.append(row)
        return idx
    pos=add("f",[0,0,0, .6,0,0, 0,.6,0],"VEC3",5126,3,34962,([0,0,0],[.6,.6,0]))
    normal=add("f",[0,0,1]*3,"VEC3",5126,3,34962)
    color=add("f",[.2,.6,.9,1]*3,"VEC4",5126,3,34962)
    indices=add("H",[0,1,2],"SCALAR",5123,3,34963)
    attribs={"POSITION":pos,"NORMAL":normal,"COLOR_0":color}
    primitive={"attributes":attribs,"indices":indices,"material":0,"mode":4}
    m={"name":"SyntheticTriangle","primitives":[primitive]}
    obj={"asset":{"version":"2.0","generator":"LR130 authored synthetic triangle"},
         "accessors":accessors,"bufferViews":views,"buffers":[],
         "materials":[{"name":"FixtureMat","doubleSided":True,"pbrMetallicRoughness":{"metallicFactor":0,"roughnessFactor":1}}],
         "meshes":[m],"nodes":[{"mesh":0,"name":"TriangleUnit"}],"scene":0,"scenes":[{"nodes":[0]}]}
    if skin:
        attribs["JOINTS_0"]=add("H",[0,0,0,0, 1,0,0,0, 1,0,0,0],"VEC4",5123,3,34962)
        attribs["WEIGHTS_0"]=add("f",[1,0,0,0]*3,"VEC4",5126,3,34962)
        ident=[1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1]
        offset=ident.copy()
        offset[13]=-.20
        binds=add("f",ident+offset,"MAT4",5126,2)
        obj["nodes"][0]["skin"]=0
        obj["nodes"] += [{"name":"HingeRoot","children":[2]},{"name":"HingeTip","translation":[0,.20,0]}]
        obj["scenes"][0]["nodes"].append(1)
        obj["skins"]=[{"joints":[1,2],"skeleton":1,"inverseBindMatrices":binds,"name":"TwoJointFixture"}]
    if morph:
        motion=add("f",[0,0,0, .18,0,0, 0,.24,0],"VEC3",5126,3,34962,([0,0,0],[.18,.24,0]))
        primitive["targets"]=[{"POSITION":motion}]
        m["weights"]=[0.0]
        m["extras"]={"targetNames":["Travel"]}
    if animation:
        t=add("f",[0,1],"SCALAR",5126,2,bounds=([0],[1]))
        rotation=add("f",[0,0,0,1, 0,0,math.sin(math.pi/12),math.cos(math.pi/12)],"VEC4",5126,2)
        morph_track=add("f",[0,1],"SCALAR",5126,2)
        obj["animations"]=[{"name":"TransportProof",
            "samplers":[{"input":t,"output":rotation,"interpolation":"LINEAR"},
                        {"input":t,"output":morph_track,"interpolation":"LINEAR"}],
            "channels":[{"sampler":0,"target":{"node":2,"path":"rotation"}},
                        {"sampler":1,"target":{"node":0,"path":"weights"}}]}]
    obj["buffers"]=[{"uri":"data:application/octet-stream;base64,"+base64.b64encode(buf).decode(),
                     "byteLength":len(buf)}]
    return (json.dumps(obj,allow_nan=False,sort_keys=True,separators=(",",":"))+"\n").encode()
