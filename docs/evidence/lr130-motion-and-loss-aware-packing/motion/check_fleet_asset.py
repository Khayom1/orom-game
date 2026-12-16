#!/usr/bin/env python3
"""Separate portable scene-tree/bind comparison; never reads or animates the base mesh vertices."""
import argparse
from hashlib import sha256
import json
from pathlib import Path
from struct import unpack_from

BASE="9fa71560e5b3c37593b2dcf2b9e6443b97cf40f174ce32b683177d4e2e146230"
RIG="3741babfd8ec68d2063d46e334944a5b84e87d9c5b56b4e0c352e05fa2b69b99"


def need(ok,m):
    if not ok:raise ValueError(m)


def h(raw):return sha256(raw).hexdigest()


def parse(raw):
    a,v,total=unpack_from("<4sII",raw)
    n,j=unpack_from("<I4s",raw,12)
    p,k=unpack_from("<I4s",raw,20+n)
    need((a,v,total,j,k)==(b"glTF",2,len(raw),b"JSON",b"BIN\0") and 28+n+p==total,"exact GLB structures")
    return json.loads(raw[20:20+n]),raw[28+n:]


def signature(n):
    return (n["name"],tuple(n.get("children",[])),tuple(n.get("translation",[0,0,0])),
            tuple(n.get("rotation",[0,0,0,1])),tuple(n.get("scale",[1,1,1])),n.get("mesh"),n.get("skin"),
            n.get("matrix"),n.get("camera"))


def binds(doc,buf,skin):
    a=doc["accessors"][skin["inverseBindMatrices"]]
    v=doc["bufferViews"][a["bufferView"]]
    off=v.get("byteOffset",0)+a.get("byteOffset",0)
    need(a["type"]=="MAT4" and a["count"]==21 and a["componentType"]==5126 and
         0<=off<=len(buf)-64*21 and v.get("byteStride",64)==64,"same packed MAT4 order")
    return buf[off:off+64*21]


def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument("--bundle",type=Path,required=True)
    ap.add_argument("--fleet",type=Path,required=True)
    a=ap.parse_args()
    base=a.fleet.read_bytes();motion=(a.bundle/"lr130_detached_motion.glb").read_bytes()
    rig=(a.bundle/"rig-contract.exact.json").read_bytes()
    need(h(base)==BASE and len(base)==392140 and h(rig)==RIG,"exact author-approved base and rig preimages")
    A,b=parse(base);M,d=parse(motion)
    need(len(A["skins"])==len(M["skins"])==1,"one armature")
    x=A["skins"][0];y=M["skins"][0]
    need([signature(n) for n in A["nodes"]]==[signature(n) for n in M["nodes"]],"same local basis and named topology; no semantic retarget")
    need(x["skeleton"]==y["skeleton"] and x["joints"]==y["joints"] and binds(A,b,x)==binds(M,d,y),
         "same armature, skin matrix ordering and exact inverse-bind bytes")
    need(A["scenes"][A["scene"]]["nodes"]==M["scenes"][M["scene"]]["nodes"],"same neutral scene root index")
    matrix_bytes=binds(A,b,x)
    joints=set(x["joints"])
    tracks=[c["target"] for anim in M["animations"] for c in anim["channels"]]
    need(all(t["node"] in joints for t in tracks) and not A.get("animations"),"original animation tracks only on exact base joint indices")
    groups={t["path"] for t in tracks}
    need(groups=={"translation","rotation"},"bounded track shape")
    print(json.dumps({"schema":"orom.lr130.detach_motion_fleet_rest_match/1","fleet_GLB_sha256":BASE,
      "motion_GLB_sha256":h(motion),"rig_contract_sha256":RIG,"exact_node_signatures":len(M["nodes"]),
      "exact_skin_joint_order":len(x["joints"]),"exact_inverse_bind_bytes":len(matrix_bytes),
      "inverse_bind_sha256":h(matrix_bytes),"channels_at_base_joint_indices":len(tracks),
      "base_had_embedded_animations":False,"exact_glTF_declared_skeleton_node":M["nodes"][y["skeleton"]]["name"],
      "base_mesh_vertices_read_to_measure_deformation":False,"native_or_base_animation_or_merge_executed":False},
      sort_keys=True,indent=2))

if __name__=="__main__":main()
