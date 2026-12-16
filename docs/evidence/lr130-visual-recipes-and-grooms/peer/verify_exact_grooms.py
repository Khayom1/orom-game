#!/usr/bin/env python3
"""Detached original adult v1 groom closure, geometry, attachment, and bounded face/ear test."""
from bisect import bisect_right
from collections import Counter,defaultdict
from hashlib import sha256
from itertools import combinations
from math import dist,sqrt
from pathlib import Path
from types import ModuleType
import json,struct,sys

P=Path(__file__).resolve().parent
S=P.parent
A=S/"orom-lr130-roster-visual-variants"
B=S/"orom-lr130-roster-visual-v11-comparison"
V1=S/"orom-lr130-shared-character-rig"
V2=S/"orom-lr130-shared-character-rig-v1.1"
G=S/"orom-lr130-character-asset-static-gate"
MAN="e0c48c4a50450cf81d6b4e320fbb788ea92d6f1425c84e833df9195188389958"
REP="66829a726b2a64ab158e67e658f937fa6e12bc47c46060faf38291dcb624840b"
C_MAN="fc7ad4c3872f880435a6efc40bdf4cfa8f48cc45f2b8ad5a8f93a1be7117c73c"
C_REP="efc13a79a0a2eaeb1bb59c04df3f63a5b3f176ddf4f6572a8622640ee12c3b4b"
RIG="3741babfd8ec68d2063d46e334944a5b84e87d9c5b56b4e0c352e05fa2b69b99"
GLB0="9fa71560e5b3c37593b2dcf2b9e6443b97cf40f174ce32b683177d4e2e146230"
GLB1="5947fb4afee1e1613d9be377a5b0b5bcb7f74aeca3d5e82e5f2d575badc0af0e"
GATE="776829f8441800a7221c118d8b8dd07ee49784741c3e2a9fc23225f3ab5fd8dd"
HEAD=("Eye_Glint","Eye_Iris","Eye_Ivory","Eye_Pupil","Face_Brow","Nostril","Skin_Lip","Skin_Shaded","Skin_Warm")
SIZES=(770,1536)
ANCHOR=(0.,1.752,-.010)
ORIGIN=(0.,1.668,-.010)
EPS=.00005
C=Counter()

def ck(k,p):
    if not p:raise ValueError(k)
    C[k]+=1

def d(b):return sha256(b).hexdigest()

def read(p,sha,n=None):
    ck("safe_direct_sealed_input",p.is_file() and p.resolve()==p)
    b=p.read_bytes()
    ck("exact_digest_and_length",d(b)==sha and (n is None or len(b)==n))
    return b

def freeze(p,h):
    f=json.loads(read(p/"freeze-manifest.json",h))
    for name,row in f["files"].items():read(p/name,row["sha256"],row["bytes"])
    return f

def step(g,raw):
    a,b=g.decode(raw)
    v,sp,vals=g.local_asset(a,b)
    return a,b,v,sp,vals

def prims(doc,vals):
    rows={}
    for p in doc["meshes"][0]["primitives"]:
        mat=doc["materials"][p["material"]]["name"]
        ck("primitive_is_named_triangle_group",mat not in rows and p["mode"]==4)
        pp=vals[p["attributes"]["POSITION"]][3]
        iii=[i for (i,) in vals[p["indices"]][3]]
        ck("every_face_index_inside_its_decoded_geometry",len(iii)%3==0 and all(0<=x<len(pp) for x in iii))
        rows[mat]=(pp,tuple(zip(iii[::3],iii[1::3],iii[2::3])),p)
    return rows

def fp(g,a,b,i):
    s=a["accessors"][i];v=a["bufferViews"][s["bufferView"]]
    n,o=s["count"],v.get("byteOffset",0)+s.get("byteOffset",0)
    col,k=g.DIM[s["type"]];size=g.COMP[s["componentType"]][1]
    stride=v.get("byteStride",col*k*size)
    ck("same_raw_pack_width_finite_accessor_scope",col in (1,4) and o+(n-1)*stride+col*k*size<=len(b))
    return {k:x for k,x in s.items() if k!="bufferView"},d(b"".join(b[o+k*stride:o+k*stride+col*s0] for k in range(n) for s0 in (g.DIM[s["type"]][1]*size,)))

def sub(a,b):return tuple(x-y for x,y in zip(a,b))
def add(a,b):return tuple(x+y for x,y in zip(a,b))
def dot(a,b):return sum(x*y for x,y in zip(a,b))
def cross(a,b):return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])
def bounds(points):return tuple((min(x),max(x)) for x in zip(*points))

def geo_tri(points,faces):return tuple(tuple(points[i] for i in f) for f in faces)

def head_envelopes(rows):
    warm,f,_=rows["Skin_Warm"]
    ck("exact_warm_skin_triangles_known_only_on_pinned_base",len(warm)==1520 and len(f)==2680 and
       dist(warm[480],(.044,1.55,.018))<1e-6 and abs(warm[480+11*32][1]-1.781)<1e-6)
    head=geo_tri(warm,[x for x in f if min(x)>=480 and max(x)<930])
    subfaces=list(geo_tri(warm,[x for x in f if min(x)>=930]))
    for k in HEAD[:-1]:
        p,faces,_=rows[k]
        subfaces.extend(geo_tri(p,[face for face in faces if all(p[j][1]>1.58 for j in face)]))
    ck("bounded_head_and_protected_surface_counts_exact",len(head)==768 and len(subfaces)==2950)
    return head,subfaces

def face_no_overlap(outer,protected):
    # Independent Y-sweep. Same conservative boxes/tolerance, no ray or
    # body state, no re-render, and does not test nonselected faces.
    pb=sorted((bounds(f) for f in protected),key=lambda b:b[1][0])
    yl=[b[1][0] for b in pb]
    possible=0; tested=0
    for f in outer:
        q=bounds(f)
        for candidate in pb[:bisect_right(yl,q[1][1]+EPS)]:
            if candidate[1][1]<q[1][0]-EPS:continue
            tested+=1
            if candidate[0][0]<=q[0][1]+EPS and candidate[0][1]>=q[0][0]-EPS and candidate[2][0]<=q[2][1]+EPS and candidate[2][1]>=q[2][0]-EPS:
                possible+=1
    return len(outer)*len(protected),tested,possible

def ray_depth(head,point):
    v=sub(point,ORIGIN);length=sqrt(dot(v,v));dir0=tuple(x/length for x in v)
    best=float("inf")
    for a,b,c in head:
        p=sub(b,a);q=sub(c,a);h=cross(dir0,q);zero=dot(p,h)
        if abs(zero)<1e-9:continue
        s=sub(ORIGIN,a);u=dot(s,h)/zero
        if not -1e-6<=u<=1.000001:continue
        ss=cross(s,p);w=dot(dir0,ss)/zero
        if w<-1e-6 or u+w>1.000001:continue
        t=dot(q,ss)/zero
        if 0<t<best:best=t
    ck("sampled_ray_reaches_exact_closed_scalp",best<float("inf"))
    return length-best

def main():
    manifest0=freeze(A,MAN);optional=freeze(B,C_MAN)
    report=json.loads(read(A/"source-replay.json",REP))
    comp=json.loads(read(B/"detached-comparison.json",C_REP))
    reg=json.loads(read(A/"hair-registry.json",manifest0["files"]["hair-registry.json"]["sha256"]))
    rig=json.loads(read(V1/"src/rig-contract.json",RIG))
    ck("exact_role_and_binding_not_159_modeled_or_spawned_actors",manifest0["only_exact_detached_original_adult_rig"]["contract"]==RIG and
       manifest0["records"]["roster_actors"]==159 and manifest0["records"]["modeled_actors"]==manifest0["records"]["spawned_actors"]==0 and
       report["invariants"]["actual_hair_mounted"] is False)
    ck("no_age_headwear_or_dynamic_fit_claim",reg["age_shape_scaling_or_hair_headwear_stacking_proven"] is False and
       reg["full_motion_deformation_or_all_mesh_intersection_proven"] is False and
       comp["not_run_or_authorized"]["v11_module_metadata_reissuing"] is True)
    g=ModuleType("exact_lr130_glb_gate_readonly")
    sys.modules[g.__name__]=g
    exec(compile(read(G/"glb_character_gate.py",GATE),"<pinned static parser>","exec"),g.__dict__)
    older,bo,_,_,ov=step(g,read(V1/"asset/original_adult_neutral_a.glb",GLB0))
    newer,bn,_,_,nv=step(g,read(V2/"asset/original_adult_neutral_a.glb",GLB1))
    old=prims(older,ov);new=prims(newer,nv)
    n,gg,parent=g.graph(older)
    i=next(i for i,z in enumerate(n) if z["name"]=="Anchor_Hair")
    ck("exact_attachment_rest_parent_axes_and_original_adult_bytes",n[parent[i]]["name"]=="Head" and
       dist(g.point(gg[i],(0,0,0)),ANCHOR)<1e-8 and
       tuple(next(x["rest_m"] for x in rig["slots"] if x["name"]=="Anchor_Hair"))==tuple(reg["adult_anchor_m"])==ANCHOR and
       older["nodes"]==newer["nodes"] and older["materials"]==newer["materials"])
    for k in HEAD:
        o=old[k][2];r=new[k][2]
        ck("optional_head_only_v11_raw_geometry_skin_prim_content_exact",o["material"]==r["material"] and
           fp(g,older,bo,o["indices"])==fp(g,newer,bn,r["indices"]) and
           set(o["attributes"])==set(r["attributes"]) and all(
            fp(g,older,bo,o["attributes"][key])==fp(g,newer,bn,r["attributes"][key]) for key in o["attributes"]))
    ck("optional_head_comparison_has_no_reissued_hair_or_runtime_scope",
       comp["verified"]["matched_views"]==8 and comp["verified"]["matched_assets"]==4 and
       comp["verified"]["module_GLBS_all_still_name_original_v1"] is True and optional["modules_still_v1_only_no_native_v11_authority"] is True)
    oldhead,protect=head_envelopes(old); newhead,newprotect=head_envelopes(new)
    ck("exact_v11_head_and_protected_geometry_only_has_stable_neutral_surface",oldhead==newhead and protect==newprotect)
    ars=(A/"render_atlas.py").read_text()
    ck("only_one_selected_replacement_and_Hair_Base_removed_in_archived_illustration",
       old["Hair_Base"]!=new["Hair_Base"] and 'if mat[\'name\']==\'Hair_Base\':' in ars and "view(can,m,[*base,asset],yaw" in ars)
    geometry={};trace={}
    for key,row in sorted(reg["module_assets"].items()):
        name=row["asset"];raw=read(A/"hair"/name,row["sha256"],row["bytes"]);a,b,vi,spec,vals=step(g,raw)
        ck("one_standalone_unstacked_module_no_skeleton_animation_or_hidden_renderables",len(a["meshes"])==len(a["nodes"])==
           len(a["materials"])==1 and a["scenes"]==[{"nodes":[0]}] and a["nodes"][0]["mesh"]==0 and
           not a.get("images") and not a.get("skins") and not a.get("animations"))
        ck("one_rigid_identity_local_transform",g.node_matrix(a["nodes"][0])==g.IDENT)
        e=a["nodes"][0]["extras"]
        ck("only_v1_even_with_unchanged_v11_pose_metadata_and_exclusive_attachment",
           e["rig_contract_sha256"]==RIG and e["base_adult_glb_sha256"]==GLB0!=GLB1 and
           e["attach_under_exact_anchor"]=="Anchor_Hair" and e["authored_Rig_parent_bone"]=="Head" and
           e["requires_base_hair_hidden_in_a_future_adapter"]=="Hair_Base" and e["headwear_or_another_hair_layer_clearance_proven"] is False)
        ck("verified_opacity_material_and_vertex_alpha_not_transparency_hack",g.images_and_materials(a,vi,b)==(1,0) and
           a["materials"][0]["alphaMode"]=="OPAQUE" and a["materials"][0]["pbrMetallicRoughness"]["baseColorFactor"][3]==1.0)
        p=a["meshes"][0]["primitives"][0]
        ck("only_static_shape_raw_position_normal_rgba_and_index_accessors",set(p["attributes"])=={"POSITION","NORMAL","COLOR_0"} and
           len(vals)==4 and vals[2][:3]==("VEC4",5121,True) and all(x[3]==255 for x in vals[2][3]))
        local,faces,_=prims(a,vals)["LR130_Hair_Overrideable"]
        ck("known_vertex_triangle_counts_and_finite_normals",len(local)==SIZES[0] and len(faces)==SIZES[1] and
           all(abs(dot(n,n)-1.)<1e-5 for n in vals[1][3]))
        edges=Counter();directed=Counter();links=defaultdict(set);vol=0.;areas=[]
        for i,j,z in faces:
            x,y,w=local[i],local[j],local[z]
            e0=sub(y,x);e1=sub(w,x);n0=cross(e0,e1);areas.append(sqrt(dot(n0,n0))/2)
            vol+=dot(x,cross(y,w))/6.
            for p0,p1 in ((i,j),(j,z),(z,i)):
                edges[tuple(sorted((p0,p1)))]+=1;directed[(p0,p1)]+=1;links[p0].add(p1);links[p1].add(p0)
        reached={0};pending=[0]
        while pending:
            missing=links[pending.pop()]-reached
            reached|=missing;pending.extend(missing)
        ck("single_connected_closed_oriented_positive_volume_shell",
           all(n==2 for n in edges.values()) and all(directed[(z,i)]==1 and n==1 for (i,z),n in directed.items()) and
           len(reached)==len(local) and min(areas)>0 and vol>0 and len(local)-len(edges)+len(faces)==2)
        mesh=tuple(add(x,ANCHOR) for x in local);ranges=bounds(mesh)
        ck("absolute_metre_envelope_matches_declared_adult_groom_bounds",all(abs(x)<=.118 and 1.597<=y<=1.794 and z<=.112 and (z<.067 or y>1.676)
           for x,y,z in mesh) and [[round(ranges[i][k]*1000,2) for i in range(3)] for k in range(2)]==row["bounds_abs_mm"])
        exterior=tuple(face for face in faces if max(face)<385)
        ck("independently_selected_exterior_surface_matches_sealed_inventory",len(exterior)==row["outer_triangles"]==736)
        all_pairs,y_pairs,full=face_no_overlap(geo_tri(mesh,exterior),protect)
        ck("exact_neutral_outer_faces_are_conservatively_disjoint_from_specified_face_ears",all_pairs==2171200 and full==0)
        sampled=[mesh[i] for i in (0,1,17,33,79,115,151,194,228,260,288,315,347,384)]
        sampled.extend(tuple(sum(mesh[j][k] for j in f)/3 for k in range(3)) for f in exterior[::57])
        measured=[ray_depth(oldhead,x) for x in sampled]
        rim=[ray_depth(oldhead,mesh[j]) for j in range(738,770,4)]
        ck("independent_representative_static_scalp_offset_and_inner_seam_only",min(measured)>0.00045 and max(rim)<-.0015)
        geometry[key]=local
        trace[key]={"sha256":d(raw),"glb_bytes":len(raw),"vertices":len(local),"triangles":len(faces),
          "index_edges":len(edges),"bounds_in_metres_absolute":ranges,"sealed_closed_shell_volume_mm3":round(vol*1e9,1),
          "exact_protected_AABB_pair_extent":all_pairs,"independent_interesting_y_pair_count":y_pairs,
          "possible_protected_AABB_overlaps":full,"outer_radial_sample_count":len(sampled),
          "minimum_outer_sample_offset_mm":round(1000*min(measured),4),"max_inner_rim_sample_mm":round(1000*max(rim),4)}
    for a,b in combinations(sorted(geometry),2):
        ck("four_hair_assets_differ_in_vertices_not_only_names_or_color",sum(dist(x,y)>1e-6 for x,y in zip(geometry[a],geometry[b]))>700)
    ck("exactly_four_unique_GLB_assets",len(geometry)==len({v["sha256"] for v in trace.values()})==4)
    image0=read(A/"adult-hair-neutral-rest.png",manifest0["files"]["adult-hair-neutral-rest.png"]["sha256"])
    image1=read(B/"same-head-comparison.png",optional["files"]["same-head-comparison.png"]["sha256"])
    out={"schema":"orom.lr130.original-groom-static-independent-peer/1",
         "status":"ACCEPT_FOUR_EXACT_V1_NEUTRAL_ADULT_REPLACEMENT_GROOMS__NO_MOTION_V11_OR_STOCK_CERTIFICATION",
         "author_manifest_sha256":MAN,"author_receipt_sha256":REP,"comparison_manifest_sha256":C_MAN,"comparison_receipt_sha256":C_REP,
         "exact_rig_contract_sha256":RIG,"exact_original_attachment_glb_sha256":GLB0,"head_comparison_only_glb_sha256":GLB1,
         "assertions":sum(C.values()),"controls":dict(C),"assets":trace,
         "sealed_CPU_still_files_looked_at_not_regenerated":[d(image0),d(image1)],
         "geometry_only_neutral_no_stacking_skinning_movement_youth_clothing_or_game_proof":True,
         "did_not_mint_apply_or_publish_assets":True}
    print(json.dumps(out,indent=2,sort_keys=True))

if __name__=="__main__":main()
