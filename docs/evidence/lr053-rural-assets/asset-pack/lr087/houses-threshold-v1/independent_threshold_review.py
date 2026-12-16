#!/usr/bin/env python3
"""Independent LR-093 localized house plinth and doorway ramp review."""
import argparse
from collections import Counter
from hashlib import sha1,sha256
from itertools import combinations,product
import json
from math import atan2,cos,hypot,pi,sin
from pathlib import Path
from struct import unpack_from

EPS=2e-6
PINS={"du_hujra_far.glb":"11f10f13c1b4e7f0ebc565649028d88a4449da5b",
      "du_hujra_near.glb":"0c7d6dd6c234ac338c277105bbeef8b9d7abb427",
      "gil_i_safed_far.glb":"bf4b94e014b92532fd4d0860ab26dcfdac174c10",
      "gil_i_safed_near.glb":"e01acff3c649d5056be8ca9a5caee9872808ce66",
      "havlii_bogh_far.glb":"1911aefd03c63898c87b9496a869ccd6d2d2d104",
      "havlii_bogh_near.glb":"b4fc1b9f0b8c3985d86bbea2763f3b3ad667b17a",
      "inventory.json":"391b064ad1aa302c01ba456d859207f4ddb447c4"}


def check(c,msg):
    if not c: raise ValueError(msg)


def pin(val): return sha1(f"blob {len(val)}\0".encode()+val).hexdigest()
def sha(val): return sha256(val).hexdigest()
def sub(a,b): return tuple(x-y for x,y in zip(a,b))
def add(a,b): return tuple(x+y for x,y in zip(a,b))
def mul(a,n): return tuple(x*n for x in a)
def dot(a,b): return sum(x*y for x,y in zip(a,b))
def cross(a,b): return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])
def bounds(a): return tuple(map(min,zip(*a))),tuple(map(max,zip(*a)))


def parse_mesh(data):
    mark,rev,size,jl,kind=unpack_from("<4sIII4s",data)
    check((mark,rev,size,kind)==(b"glTF",2,len(data),b"JSON"),"invalid header")
    doc=json.loads(data[20:20+jl]); n,tag=unpack_from("<I4s",data,20+jl)
    check(tag==b"BIN\0" and 28+jl+n==len(data) and
          doc["buffers"]==[{"byteLength":n}],"invalid BIN")
    check(len(doc["materials"])==1 and not any(x in doc for x in
          ("images","textures","skins","animations")),"external or extra asset state")

    def take(i,width):
        a=doc["accessors"][i]; v=doc["bufferViews"][a["bufferView"]]
        check(v["buffer"]==0 and v["byteLength"]==a["count"]*width,"array")
        o=28+jl+v["byteOffset"]+a.get("byteOffset",0)
        check(o+width*a["count"]<=len(data),"array outside BIN")
        return [data[o+j*width:o+(j+1)*width] for j in range(a["count"])]

    surfaces={}
    for node in doc["nodes"]:
        check(set(node)=={"name","mesh"},"unexpected local origin")
        (p,)=doc["meshes"][node["mesh"]]["primitives"]
        check(p.get("mode",4)==4 and "indices" not in p and p["material"]==0,"nonindexed layout")
        a=p["attributes"]
        xs=take(a["POSITION"],12); ns=take(a["NORMAL"],12); cs=take(a["COLOR_0"],4)
        check(len(xs)==len(ns)==len(cs) and len(xs)%3==0,"mismatched vertex streams")
        rows=[(unpack_from("<3f",p),n,c) for p,n,c in zip(xs,ns,cs)]
        alltris=[tuple(rows[j:j+3]) for j in range(0,len(rows),3)]
        for face in alltris:
            x,y,z=tuple(p[0] for p in face)
            normal=cross(sub(y,x),sub(z,x))
            check(hypot(*normal)>1e-9 and all(dot(normal,unpack_from("<3f",p[1]))>0 for p in face),
                  "triangle/winding/normals")
        surfaces[node["name"]]=alltris
    return surfaces,doc["materials"]


def point(face): return tuple(p[0] for p in face)


def roof_center(record,d):
    room=next(r for r in record["buildings"] if r["id"]==d["id"].split("_дар_")[0])
    ext=tuple(room["entry_front"])
    side=cross((0,1,0),ext)
    h=d["hinge"]
    boundary=max(dot(p,ext) for p in room["outline"])
    c=add(add(h,mul(side,d["width_m"]/2)),mul(ext,boundary-dot(h,ext)))
    check(abs(boundary-dot(h,ext)-.19)<EPS,"wrong portal axis")
    return c,side,ext


def local(p,c,side,ext):
    y=sub(p,c)
    return (dot(y,side),y[1],dot(y,ext))


def world(p,c,side,ext):
    return add(c,add(mul(side,p[0]),add((0,p[1],0),mul(ext,p[2]))))


def box_form(rows,c,side,ext):
    if len(rows)!=12: return None
    faces=[tuple(local(p[0],c,side,ext) for p in t) for t in rows]
    a,b=bounds([v for t in faces for v in t])
    normals=Counter()
    for t in faces:
        axes=[k for k in range(3) if max(p[k] for p in t)-min(p[k] for p in t)<EPS]
        if len(axes)!=1: return None
        k=axes[0]
        wall=0 if abs(t[0][k]-a[k])<EPS else (1 if abs(t[0][k]-b[k])<EPS else -1)
        if wall<0:return None
        normals[(k,wall)]+=1
    if set(normals.values())!={2} or len(normals)!=6:return None
    return a,b


def select_crop(stock,profiles):
    allowed={}
    for c,side,ext,d in profiles:
        chosen=[]
        for i in range(len(stock)-11):
            r=box_form(stock[i:i+12],c,side,ext)
            if not r:continue
            a,b=r
            if abs(a[1]-.027)<EPS and abs(b[1]-.187)<EPS and abs(a[2]-.007)<EPS and abs(b[2]-.044)<EPS and abs(b[0]-a[0]-.25)<EPS and min(b[0],.52)>max(a[0],-.52)+EPS:
                chosen.append((i,a,b,c,side,ext))
        check(len(chosen)==3,"exactly three authored cuboids per door")
        allowed[d["id"]]=chosen
    return allowed


def inspect_crop(stock,new,profiles):
    authorized=select_crop(stock,profiles)
    removed=Counter()
    remnants=[]
    for values in authorized.values():
        for first,a,b,c,side,ext in values:
            region=stock[first:first+12]
            removed.update(region)
            for lo,hi in ((a[0],min(b[0],-.52)),(max(a[0],.52),b[0])):
                if hi-lo<=EPS: continue
                expected=[]
                for tri in region:
                    tri_out=[]
                    for xyz,n,tint in tri:
                        u,y,z=local(xyz,c,side,ext)
                        tri_out.append((world((lo if abs(u-a[0])<EPS else hi,y,z),c,side,ext),n,tint))
                    expected.append(tuple(tri_out))
                remnants.extend(expected)
    stable=Counter(stock)-removed
    actual=Counter(new)
    check(stable<=actual,"stock outside doorway changed")
    added=list((actual-stable).elements())
    check(len(added)==len(remnants),"lost or surplus retained material")
    for expected in remnants:
        n=next((j for j,t in enumerate(added) if all(
                hypot(*sub(v[0],w[0]))<EPS and v[1:]==w[1:] for v,w in zip(t,expected))),None)
        check(n is not None,"a decorative remnant, tint or normal outside aperture does not match")
        added.pop(n)
    return {"eligible_stock_plinth_cuboids":sum(map(len,authorized.values())),
            "preserved_plinth_remnant_triangles":len(remnants),
            "stock_unchanged_compound_triangles":sum(stable.values())}


def inside_box(tri,lo,hi):
    # Separating axes for box and triangle, including both direction bases.
    a,b,c=tri
    bc=tuple((x+y)/2 for x,y in zip(lo,hi)); ext=tuple((y-x)/2 for x,y in zip(lo,hi))
    bounds_=bounds(tri)
    if any(t<lo[i]+EPS or s>hi[i]-EPS for i,(s,t) in enumerate(zip(*bounds_))):return False
    tri0=[sub(p,bc) for p in tri]
    edges=(sub(b,a),sub(c,b),sub(a,c))
    unit=((1,0,0),(0,1,0),(0,0,1))
    axes=[*unit,cross(edges[0],edges[1]),*(cross(e,v) for e in edges for v in unit)]
    for axis in axes:
        norm=hypot(*axis)
        if norm<EPS:continue
        axis=mul(axis,1/norm)
        radius=dot(tuple(map(abs,axis)),ext)
        dots=[dot(axis,v) for v in tri0]
        if min(dots)>radius+EPS or max(dots)<-radius-EPS:return False
    return True


def find_height(mesh,xz):
    x,z=xz; high=-float("inf")
    for ((ax,ay,az),(bx,by,bz),(cx,cy,cz)) in mesh:
        if min(ay,by,cy)>.002:continue
        ax0,bx0,cx0=(ax,ay,az),(bx,by,bz),(cx,cy,cz)
        n=cross(sub(bx0,ax0),sub(cx0,ax0))
        if n[1]<=1e-9:continue
        px,py,pz=(x,0,z)
        # Barycentric formula in projection on XZ. Independent of upper face order.
        den=(bz-cz)*(ax-cx)+(cx-bx)*(az-cz)
        if abs(den)<1e-12:continue
        s=((bz-cz)*(px-cx)+(cx-bx)*(pz-cz))/den
        t=((cz-az)*(px-cx)+(ax-cx)*(pz-cz))/den
        if min(s,t,1-s-t)<-EPS:continue
        y=s*ay+t*by+(1-s-t)*cy
        if y<=.002:high=max(high,y)
    return high


def ramp_surface(triangles,shape,c,side,ext):
    p=shape["points_compound_local_m"]
    check(len(p)==10 and shape["visual_and_collision_origin"]==[0,0,0] and
          shape["shape"]=="convex_hull" and shape["same_shape_near_far"] is True,"single shared hull")
    pts={tuple(round(x,6) for x in v) for t in triangles for v in t}
    check(pts=={tuple(round(x,6) for x in v) for v in p} and len(triangles)==16,"mesh/hull parity")
    directed=Counter((a,b) for t in triangles for a,b in zip(t,t[1:]+t[:1]))
    check(len(directed)==48 and set(directed.values())=={1} and all((b,a) in directed for a,b in directed),
          "ramp not a directed manifold")
    gradient=[]; tops=[]
    algebra=lambda t:-.07/.84*max(t[2],abs(t[0])-.42,0)
    for t in triangles:
        r=tuple(local(v,c,side,ext) for v in t)
        a,b,c0=r
        u=cross(sub(b,a),sub(c0,a)); n=mul(u,1/hypot(*u))
        check(all(dot(n,sub(local(v,c,side,ext),a))<EPS for t0 in triangles for v in t0),
              "mesh triangle outside support plane; not the convex collider")
        if n[1]>EPS:
            g=hypot(n[0],n[2])/n[1]
            check(abs(g-1/12)<4e-7 and all(abs(q[1]-algebra(q))<EPS for q in r),"wrong top plane")
            tops.append(r); gradient.append(g)
    check(len(tops)==4,"expected complete three-part top")
    return max(gradient)


def hull_overlap(triangle, ramp, planes):
    # Clip against the actual imported convex skin half spaces, eroded by
    # epsilon so co-owned boundary contacts are not strict penetrations.
    p=list(triangle)
    for n,d in planes:
        result=[]
        for a,b in zip(p,p[1:]+p[:1]):
            ca,cb=dot(n,a)-d+EPS,dot(n,b)-d+EPS
            if ca<=0:
                result.append(a)
            if (ca<=0)!=(cb<=0):
                result.append(add(a,mul(sub(b,a),ca/(ca-cb))))
        p=result
        if not p:return False
    return len(p)>=3


def intersection_review(plate,source_meshes,proxies):
    pts=sorted(set(v for t in plate for v in t))
    planes=[]; edges=set()
    for tri in plate:
        a,b,c=tri
        edge=cross(sub(b,a),sub(c,a))
        n=mul(edge,1/hypot(*edge)); planes.append((n,dot(n,a)))
        edges.update(tuple(sorted((p,q))) for p,q in ((a,b),(b,c),(c,a)))
    solid_box=bounds(pts)
    checks={}
    for label, mesh in source_meshes.items():
        found=0
        for triangle in mesh:
            if all(abs(v[1]+.07)<EPS for v in triangle):continue
            lo,hi=bounds(triangle)
            if any(hi[i]<=solid_box[0][i]+EPS or lo[i]>=solid_box[1][i]-EPS for i in range(3)):continue
            found+=1
            check(not hull_overlap(triangle,plate,planes),"actual ramp pierces non-yard shell")
        checks[label]=found
    # Convex-polyhedron/AABB separating axes are the two face-normal
    # families and all pairwise nonzero edge directions.
    units=((1,0,0),(0,1,0),(0,0,1))
    axes=list(units)+[n for n,d in planes]
    for p,q in edges:
        for axis in units:
            w=cross(sub(q,p),axis)
            if hypot(*w)>EPS:axes.append(mul(w,1/hypot(*w)))
    intervals=[(a,(min(dot(a,p) for p in pts),max(dot(a,p) for p in pts))) for a in axes]
    count=0
    for b in proxies:
        if b["kind"]=="walkable_floor":continue
        count+=1
        vertices=tuple(product(*zip(b["min"],b["max"])))
        for n,(x,y) in intervals:
            lo=min(dot(n,p) for p in vertices); hi=max(dot(n,p) for p in vertices)
            if y<=lo+EPS or hi<=x+EPS:break
        else:
            raise ValueError("ramp overlaps existing non-support proxy: "+str(b["kind"]))
    checks["original_non_support_box_sat_tests"]=count
    center=tuple(sum(v[i] for v in pts)/len(pts) for i in range(3))
    fake=(center,add(center,(.002,0,0)),add(center,(0,0,.002)))
    check(hull_overlap(fake,plate,planes),"intrusive geometry regression not detected")
    return checks


def crossing_events(a,b,hs,side,ext):
    p,q=(local(v,hs,side,ext) for v in (a,b))
    report=[]
    for axis,value,tag in ((0,-1.26,"wing"),(0,1.26,"wing"),(2,0,"upper"),(2,.84,"toe")):
        if abs(q[axis]-p[axis])<EPS:continue
        t=(value-p[axis])/(q[axis]-p[axis])
        if not EPS<t<=1+EPS:continue
        z=add(p,mul(sub(q,p),t))
        if not (-1.26-EPS<=z[0]<=1.26+EPS and -EPS<=z[2]<=.84+EPS):continue
        grade_height=-.07/.84*max(0,z[2],abs(z[0])-.42)
        outside=0 if tag=="upper" else -.07
        check(abs(grade_height-outside)<EPS,"stock annotated path meets a new lip")
        if tag=="upper":
            check(abs(z[0])+.32<.42+EPS,"old path outside fully supported central crest")
        report.append((tag,round(z[0],6),round(z[2],6),grade_height))
    return report


def swept_out(leaf,hinge,side,ext,edge):
    # From the actual parked-open leaf to a closed position across the
    # opening, not a guarantee of native leaf movement through its frame.
    pts=[local(v,hinge,side,ext) for t in leaf for v in t]
    check(min(v[2] for v in pts)<-.75 and max(v[2] for v in pts)<.10,"parked leaf not drawn inward")
    # Exact support along outward axis under Y rotation −90–0.
    maxima=[]
    for x,_,z in pts:
        phase=atan2(x,z)
        angles=[0,pi/2]
        angles.extend(phase+j*pi for j in (-1,0,1) if 0<phase+j*pi<pi/2)
        maxima.append(max(x*sin(t)+z*cos(t) for t in angles))
    # Closing with the other yaw sign would put the long edge toward −u,
    # behind the hinge instead of spanning its +u aperture.
    far=min(pts,key=lambda v:v[2])
    check(-far[2]>.75 and far[2]<-.75,"wrong polar closing sense")
    return -dot(sub(hinge,edge),ext)-max(maxima)


def main():
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--stock",type=Path,required=True)
    cli.add_argument("--candidate",type=Path,required=True)
    a=cli.parse_args()
    originals={name:(a.stock/name).read_bytes() for name in PINS}
    check({k:pin(v) for k,v in originals.items()}==PINS,"stock immutable blob mismatch")
    stock=json.loads(originals["inventory.json"])
    contract_raw=(a.candidate/"threshold-contract.json").read_bytes()
    cfg=json.loads(contract_raw)
    evidence=json.loads((a.candidate/"threshold-evidence.json").read_bytes())
    check(cfg["stock_inputs_git_blobs"]==PINS and evidence["threshold_contract_sha256"]==sha(contract_raw),
          "contract pin drift")
    out={}
    negatives=[]
    for compound,plan in cfg["compound_assets"].items():
        stock_cfg=stock["compounds"][compound]
        old,mat=parse_mesh(originals[compound+"_near.glb"])
        far,_=parse_mesh(originals[compound+"_far.glb"])
        nref=plan["corrected_near"]; bref=plan["optional_static_ramps"]
        ndata=(a.candidate/nref["file"]).read_bytes(); rdata=(a.candidate/bref["file"]).read_bytes()
        check((sha(ndata),sha(rdata))==(nref["sha256"],bref["sha256"]) and
             sha(originals[compound+"_far.glb"])==plan["matching_unchanged_far"]["sha256"] and
             plan["matching_unchanged_far"]["immutable_git_blob"]==PINS[compound+"_far.glb"],"matched pair")
        new,nmat=parse_mesh(ndata)
        newramps,_=parse_mesh(rdata)
        ramps=newramps["optional_threshold_addon"]
        check(mat==nmat and set(new)==set(old) and
              all(new[k]==v for k,v in old.items() if k!="compound"),"parked leaf/gate/attributes changed")
        check(bounds([v[0] for bank in new.values() for t in bank for v in t])==
              bounds([v[0] for bank in old.values() for t in bank for v in t]),"lot extrema lost")
        check(bref["instantiate_once_across_lods"] and bref["preserve_existing_ground_shapes"] and
              plan["original_lot_m_unchanged"]==stock_cfg["lot_m"],"preserve foundation and lot")
        entries=stock_cfg["entrances"]
        opens=entries[1:]
        check(len(plan["entries"])==len(opens)==len(ramps)//16,"unknown ramp or portal count")
        bases=[(*roof_center(stock_cfg,d),d) for d in opens]
        cuts=inspect_crop(old["compound"],new["compound"],bases)
        try:
            inspect_crop(old["compound"],new["compound"][:-1],bases)
        except ValueError:
            negatives.append(compound+":lost_original_triangle")
        else:raise ValueError("missing outside triangle accepted")
        check(entries[0]["inward_direction"]==[0,0,-1] and
              min(p[0][2] for t in old["courtyard_open_gate"] for p in t)<entries[0]["hinge"][2]-.5,
              "yard gate should stay in unchanged open pose")
        present=[]
        for i,(data,(c,side,ext,d)) in enumerate(zip(plan["entries"],bases)):
            hs=data["ramp_high_edge_center_m"]
            check(data["id"]==d["id"] and tuple(data["ramp_entry_outward"])==ext and
                  tuple(data["inward_direction_contract"])==mul(ext,-1) and
                  data["inward_direction_stock_record"]==d["inward_direction"],
                  "door direction or aperture association")
            check(abs(dot(sub(hs,c),ext)-(0 if ext==(1,0,0) else 1.18))<EPS and
                  abs(dot(sub(hs,c),side))<EPS and abs(hs[1])<EPS,"ramp high edge not at stock apron")
            plate=[point(t) for t in ramps[i*16:(i+1)*16]]
            max_grade=ramp_surface(plate,data["paired_shape"],hs,side,ext)
            footprint=bounds([p for t in plate for p in t])
            check(all(max(abs(footprint[0][k]),abs(footprint[1][k]))<stock_cfg["lot_m"][s]/2
                      for s,k in enumerate((0,2))),"ramp crosses lot")
            hits={}
            penetration=intersection_review(plate,{k:[point(t) for ts in b.values() for t in ts]
                for k,b in (("paired_near",new),("pinned_far",far))},stock_cfg["proxy_boxes"])
            negatives.append(compound+":"+data["id"]+":introduced_ramp_triangle_refused")
            for label,b in (("stock_near",old),("paired_near",new),("pinned_far",far)):
                shell=[point(t) for t in b["compound"]]
                local_shell=[tuple(local(z,c,side,ext) for z in t) for t in shell]
                f=sum(inside_box(t,(-.32,.002,-.28),(.32,1.9,.27)) for t in local_shell)
                check((f>0)==(label=="stock_near"),"unexpected clear or blocked aperture")
                if label!="stock_near":
                    probes=[(u,-.012,0) for u in (-.32,0,.32)]+[(u,.845,-.07) for u in (-.32,0,.32)]
                    for u,v,y in probes:
                        p=world((u,0,v),hs,side,ext)
                        check(abs(find_height(shell,(p[0],p[2]))-y)<EPS,
                              "near/far raised or yard toe unsupported")
                hits[label]=f
            name,seq=d["id"].split("_дар_")
            leaf=[point(t) for t in new[f"door_{name}{int(seq)-1}"]]
            sweep_m=swept_out(leaf,d["hinge"],side,ext,hs)
            check(sweep_m>.12,"ramp could intersect inward turning leaf")
            if d["inward_direction"]!=list(mul(ext,-1)):
                projected=min(dot(sub(v,d["hinge"]),d["inward_direction"]) for t in leaf for v in t)
                check(projected<-.75,"wrong recorded outward axis regression missed")
                negatives.append(compound+":"+data["id"]+":recorded_outward_vector_refused")
            negatives.append(compound+":"+data["id"]+":stock_plinth_refused")
            present.append((hs,side,ext,footprint,data["id"],hits,max_grade,sweep_m,penetration))
        for left,right in combinations(present,2):
            lo,hi=left[3]; ol,oh=right[3]
            check(any(hi[k]<ol[k]-EPS or oh[k]<lo[k]-EPS for k in (0,2)),"ramps overlap")
        # Check every route, including other room routes crossing the current
        # wing. Only its old intended centers are certified at tall porch edges.
        route={}
        for idx,oldpath in enumerate(stock_cfg["route_segments"]):
            events=[]
            for hs,side,ext,_,eid,*_ in present:
                for start,end in zip(oldpath,oldpath[1:]):
                    events.extend((eid,*x) for x in crossing_events(start,end,hs,side,ext))
            check(sum(v[1]=="upper" for v in events)==int(idx>0),"old gate/room route incidence changed")
            route[entries[idx]["id"]]=events
        out[compound]={"localized_cut":cuts,"original_path_events":route,
                       "checked_gate_mesh_unchanged":True,
                       "entries":{eid:{"exact_aperture_triangle_hits":hits,
                                       "exact_ramp_max_grade_percent":round(100*g,6),
                                       "door_ramp_inward_gap_m":round(sweep,8),"verified_non_support_intersection_checks":penetration}
                                  for hs,side,ext,foot,eid,hits,g,sweep,penetration in present}}
    check(sum(len(a["entries"]) for a in out.values())==5,"all five doorway witnesses required")
    print(json.dumps({"reviewed_contract_sha256":sha(contract_raw),"source_commit":cfg["stock_commit"],
                      "reviewed_source_git_blobs":PINS,"compounds":out,"negative_controls":negatives,
                      "scope":"source only, exact held runtime integration, all parked doors/gates unchanged"},
                     indent=2,sort_keys=True,ensure_ascii=False))


if __name__=="__main__":
    main()
