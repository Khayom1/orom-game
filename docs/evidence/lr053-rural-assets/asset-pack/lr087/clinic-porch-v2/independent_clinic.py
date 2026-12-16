#!/usr/bin/env python3
"""Independent clinic porch/v2 paired geometry and continuous XZ route proof."""
from collections import Counter
from hashlib import sha1,sha256
from itertools import product
import json,math,re,struct,sys
from pathlib import Path

SRC="8e6b7fefacc2710a685c742ac873347f978f840e"
PINS={"clinic.json":"0b6e3c78acd96fe6075564fa647e27e101308d3b",
      "suman_far.glb":"7cb6652730ded69db92c6fb92db1df0293fbf9af",
      "suman_near.glb":"d94e91827ba48ada3b057d30407c560b3ddd0db8",
      "game/player.gd":"2d4d9fcf1b2c8595a1089927ac04b037b624cadd",
      "project.godot":"c90ac9d53b1f0496f0be56d97e7eeec7ee993338"}
CONTRACT_SHA="29f45094321b2904c72d845056cba45edc63330e1f3d996c7cd2c7b870984fa3"
R=.29
H=1.74
EPS=1e-6


def need(v,m):
    if not v:raise ValueError(m)


def sha(b):return sha256(b).hexdigest()
def blob(b):return sha1(f"blob {len(b)}\0".encode()+b).hexdigest()
def sub(a,b):return tuple(u-v for u,v in zip(a,b))
def add(a,b):return tuple(u+v for u,v in zip(a,b))
def scale(a,v):return tuple(u*v for u in a)
def dot(a,b):return sum(u*v for u,v in zip(a,b))
def cp(a,b):return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])
def rnd(a):return tuple(round(x,6) for x in a)
def area2(a,b):return a[0]*b[1]-a[1]*b[0]
def length(a):return math.sqrt(dot(a,a))
def bbox(points):return tuple(zip(*((min(c),max(c)) for c in zip(*points))))


def unpack_mesh(data):
    need(struct.unpack_from("<4sII",data)==(b"glTF",2,len(data)),"invalid GLB")
    n,kind=struct.unpack_from("<I4s",data,12)
    need(kind==b"JSON","invalid JSON chunk")
    j=json.loads(data[20:20+n])
    size,kind=struct.unpack_from("<I4s",data,20+n)
    need(kind==b"BIN\0" and 28+n+size==len(data) and j["buffers"]==[{"byteLength":size}],"illegal buffers")
    body=memoryview(data)[28+n:]
    need(j["scene"]==0 and j["scenes"]==[{"nodes":[0]}] and len(j["nodes"])==1 and
         j["nodes"][0]["mesh"]==0 and set(j["nodes"][0])=={"name","mesh"},"wrong transform")
    need(len(j["materials"])==2 and len(j["images"])==1 and "uri" not in j["images"][0],"not embedded claim")
    primitive=j["meshes"][0]["primitives"]
    need(len(primitive)==2,"expected 2 primitives")
    def read(n,fmt,ct,typ):
        q=j["accessors"][n];v=j["bufferViews"][q["bufferView"]]
        need(q["componentType"]==ct and q["type"]==typ and v["buffer"]==0 and "sparse" not in q,"not expected access")
        st=v.get("byteStride",struct.calcsize(fmt));i=v.get("byteOffset",0)+q.get("byteOffset",0)
        return [struct.unpack_from(fmt,body,i+p*st) for p in range(q["count"])]
    result=[]
    for x in primitive:
        pos=read(x["attributes"]["POSITION"],"<3f",5126,"VEC3")
        ix=[i for i, in read(x["indices"],"<H",5123,"SCALAR")]
        need(len(ix)%3==0 and max(ix)<len(pos),"index extent")
        result.extend(tuple(pos[k] for k in ix[i:i+3]) for i in range(0,len(ix),3))
    view=j["bufferViews"][j["images"][0]["bufferView"]]
    k=view.get("byteOffset",0)
    atlas=bytes(body[k:k+view["byteLength"]])
    need(atlas[:8]==b"\x89PNG\r\n\x1a\n" and struct.unpack_from(">II",atlas,16)==(512,128),"not a fixed glyph atlas")
    return result,sha(atlas)


def box_cmp(mesh,lo,hi):
    # Count and orient a complete closed six-face source solid. Bounding a
    # decorative flag by the overall roof would never verify as a box here.
    corners=set(product(*zip(lo,hi)))
    accepted=[(i,tuple(map(rnd,t))) for i,t in enumerate(mesh) if all(rnd(p) in corners for p in t)]
    need(len(accepted)==12 and set(p for i,t in accepted for p in t)==corners,"no exact closed cuboid")
    seen=Counter(); sides=Counter()
    for i,t in accepted:
        n=cp(sub(t[1],t[0]),sub(t[2],t[0]))
        axes=[k for k in range(3) if len({p[k] for p in t})==1]
        need(len(axes)==1,"triangle not on a true box side")
        k=axes[0];sign=-1 if t[0][k]==lo[k] else 1
        need(n[k]*sign>0,"inward or degenerate face")
        sides[(k,sign)]+=1
        seen.update(tuple(sorted((a,b))) for a,b in zip(t,t[1:]+t[:1]))
    need(len(sides)==6 and set(sides.values())=={2} and set(seen.values())=={2},"box not manifold")
    return set(i for i,t in accepted),sorted(tuple(sorted(t)) for i,t in accepted)


def at_height(poly,h,ascending):
    if not poly:return []
    out=[]
    def val(v):return (v[1]-h)*(1 if ascending else -1)
    for a,b in zip(poly,poly[1:]+poly[:1]):
        da,db=val(a),val(b)
        if da>=0:out.append(a)
        if (da>=0)!=(db>=0):
            out.append(add(a,scale(sub(b,a),da/(da-db))))
    return out


def orientation(a,b,c):return area2(sub(b,a),sub(c,a))


def point_seg_distance(p,a,b):
    d=sub(b,a);den=dot(d,d)
    return length(sub(p,a)) if den<1e-16 else length(sub(p,add(a,scale(d,max(0,min(1,dot(sub(p,a),d)/den))))))


def segment_pair(a,b,c,d):
    o1=orientation(a,b,c);o2=orientation(a,b,d);o3=orientation(c,d,a);o4=orientation(c,d,b)
    if o1*o2<-EPS**2 and o3*o4<-EPS**2:return 0.
    return min(point_seg_distance(a,c,d),point_seg_distance(b,c,d),point_seg_distance(c,a,b),point_seg_distance(d,a,b))


def distance_polygon(a,b,poly):
    if len(poly)==1:return point_seg_distance(poly[0],a,b)
    edges=list(zip(poly,poly[1:]+poly[:1]))
    area=abs(sum(area2(u,v) for u,v in edges))
    if area>1e-12:
        for p in (a,b):
            signs=[orientation(u,v,p) for u,v in edges]
            if min(signs)>=-EPS or max(signs)<=EPS:return 0.
    return min(segment_pair(a,b,c,d) for c,d in edges)


def direct_clearance(a,b,mesh,proxies=None,rad=R):
    foot=lambda z:min(.22,max(0,(8.7-z)/15))
    y0=min(foot(a[1]),foot(b[1]))+.001001
    y1=max(foot(a[1]),foot(b[1]))+H+.001
    dist=[]
    for i,t in mesh:
        ys=[p[1] for p in t]
        if max(ys)<y0 or min(ys)>y1:continue
        q=at_height(at_height(list(t),y0,True),y1,False)
        if q:
            v=distance_polygon(a,b,[(p[0],p[2]) for p in q])-rad
            dist.append((v,f"tri:{i}"))
    for p in proxies or []:
        lo,hi=p["min"],p["max"]
        if hi[1]<y0 or lo[1]>y1:continue
        q=[(lo[0],lo[2]),(hi[0],lo[2]),(hi[0],hi[2]),(lo[0],hi[2])]
        dist.append((distance_polygon(a,b,q)-rad,p["tag"]))
    return min(dist,default=(999,"none"))


def ray_floor(pos,tri):
    a,b,c=tri
    ax,az=a[0],a[2]
    u=sub(b,a);v=sub(c,a);p=sub(pos,(ax,az))
    delta=u[0]*v[2]-u[2]*v[0]
    if abs(delta)<1e-12:return None
    alpha=(p[0]*v[2]-p[1]*v[0])/delta
    beta=(u[0]*p[1]-u[2]*p[0])/delta
    if min(alpha,beta,1-alpha-beta)<-EPS:return None
    return a[1]+u[1]*alpha+v[1]*beta

def supports(mesh):
    hs=set()
    for lo,hi in (((-5.4,0.,-3.2),(5.4,.22,3.2)),((-2.3,0.,3.2),(2.3,.22,5.4))):
        idx,_=box_cmp(mesh,lo,hi);hs.update(idx)
    ramp=set(product((-1.08,1.08),((0.,5.4),(.22,5.4),(0.,8.7))))
    ramp={ (x,y,z) for x,(y,z) in ramp}
    idx={i for i,t in enumerate(mesh) if set(map(rnd,t))<=ramp}
    need(len(idx)==8,"sourced ramp prism")
    tops=[t for i,t in enumerate(mesh) if i in idx and cp(sub(t[1],t[0]),sub(t[2],t[0]))[1]>0]
    need(len(tops)==2 and {rnd(v) for t in tops for v in t}=={(x,y,z) for x,y,z in ramp if y!=0 or z>8},
         "complete shared ramp top")
    hs.update(idx)
    return hs


def footprint(route):
    boxes=((-5.4,5.4,-3.2,3.2),(-2.3,2.3,3.2,5.4),(-1.08,1.08,5.4,8.7))
    all_gaps=[]
    for a,b in zip(route,route[1:]):
        x0=min(a[0],b[0])-R;x1=max(a[0],b[0])+R
        z0=min(a[1],b[1])-R;z1=max(a[1],b[1])+R
        need(z0>-3.2 and z1<8.7,"entire swept original route must stay on actual support")
        for xmin,xmax,zmin,zmax in boxes:
            if zmin<=z1 and zmax>=z0:
                all_gaps.append(min(x0-xmin,xmax-x1))
    need(min(all_gaps)>.78,"support lateral reserve lost")
    return round(min(all_gaps),6)


def stock_launch(data,project):
    player=data.decode();proj=project.decode()
    want=(r"const JUMP_SPEED := ([\d.]+)",r"const GRAVITY := ([\d.]+)",
          r"capsule\.radius = ([\d.]+)",r"_standing_height := ([\d.]+)")
    numbers=[float(re.search(p,player)[1]) for p in want]
    hz=int(re.search(r"common/physics_ticks_per_second=(\d+)",proj)[1])
    need(numbers==[5.7,18.,R,H] and hz==60 and "capsule.height = _standing_height" in player,"stock motion")
    return numbers[0],numbers[1],hz


def height(pos):
    return min(.22,max(0.,(8.70-pos[1])/15))


def top_contact_proxy(pos,records):
    threshold=height(pos)+H
    vals=[]
    for p in records:
        a,b=p["min"],p["max"]
        ds=math.hypot(max(0.,a[0]-pos[0],pos[0]-b[0]),max(0.,a[2]-pos[1],pos[1]-b[2]))
        if ds<R and a[1]>threshold:
            vals.append((a[1]+R-math.sqrt(R*R-ds*ds),p["tag"]))
    return min(vals,default=(math.inf,"clear"))


def holds(doc):
    for part in ("swept cylinder","External ground","No placement or APK",
                 "near on occupancy","native LOD","last accepted world baseline"):
        need(part in doc,"native hold or cautious scope missing: "+part)
    return True


def main(folder,stock,motion):
    folder,stock,motion=map(Path,(folder,stock,motion))
    raw={n:((motion if n in ("game/player.gd","project.godot") else stock)/n).read_bytes() for n in PINS}
    need({n:blob(b) for n,b in raw.items()}==PINS,"wrong immutable stock")
    old=json.loads(raw["clinic.json"])
    package=(folder/"clinic-proxies-v2.json").read_bytes()
    need(sha(package)==CONTRACT_SHA,"unreviewed candidate")
    new=json.loads(package);e=json.loads((folder/"clinic-route-evidence.json").read_bytes())
    need(all(new[k]==v for k,v in old.items() if k!="proxies"),"not a narrow porch-only correction")
    active={p["tag"]:p for p in new["proxies"]}
    oldp={p["tag"]:p for p in old["proxies"]}
    changed=set(active)-set(oldp)
    need(len(new["proxies"])==21 and len(old["proxies"])==19 and set(oldp)-set(active)=={"porch roof"} and
         changed=={"porch soffit","porch top slab","porch front fascia"} and
         [p for p in new["proxies"] if p["tag"] not in changed]==
         [p for p in old["proxies"] if p["tag"]!="porch roof"],"changed nonporch shape")
    comp={n:(tuple(round(q+.0001,6) for q in active[n]["min"]),
             tuple(round(q-.0001,6) for q in active[n]["max"])) for n in changed}
    need({k:v[0][1] for k,v in comp.items()}=={"porch soffit":2.99,"porch top slab":3.125,"porch front fascia":2.506},
         "new boxes not built from exact visual components")
    data={};full={};box_ids={}
    path=e["route_xz_m"]
    need(len(path)==15 and path[0]==path[-1]==[0,8.39],"not accepted route definition")
    for lod in ("near","far"):
        info=old[lod]
        b=raw[info["file"]] if "file" in info else raw["suman_"+lod+".glb"]
        mesh,atlas=unpack_mesh(b)
        need(sha(b)==info["sha256"] and len(mesh)==info["triangles"],"source identity")
        box_ids[lod]={k:box_cmp(mesh,*r)[1] for k,r in comp.items()}
        s=supports(mesh)
        considered=[(i,t) for i,t in enumerate(mesh) if i not in s]
        # Direct triangle-clipped volume of each continuous XZ capsule sweep;
        # no raster samples or replication of the author's triangle AABBs.
        route=min(direct_clearance(a,b,considered) for a,b in zip(path,path[1:]))
        axis=min(direct_clearance(a,b,considered,rad=.74) for a,b in zip(path[:3],path[1:4]))
        need(route[0]>=.26499 and axis[0]>=.13999,"swept geometry evidence")
        for p in product((-.74,0,.74),(8.39,7.75,5.401,5.399,3.201,3.199,.65,-.85)):
            vals=[y for i in s if (y:=ray_floor(p,mesh[i])) is not None and y<=.221001]
            need(vals and abs(max(vals)-height(p))<.00001,"actual painted support seam")
        data[lod]={"triangle_clipped_projected_walk_margin_m":round(route[0],8),
                   "widened_axis_margin_m":round(axis[0],8),"physical_atlas_sha256":atlas,"seam_probes":24}
        full[lod]=mesh
    need(box_ids["near"]==box_ids["far"] and data["near"]["physical_atlas_sha256"]==data["far"]["physical_atlas_sha256"],
         "component/texture parity regression")
    fixed=min(direct_clearance(a,b,[],new["proxies"]) for a,b in zip(path,path[1:]))
    shifted=min(direct_clearance(a,b,[],new["proxies"],rad=.74) for a,b in zip(path[:3],path[1:4]))
    need(fixed[0]>=.26499 and shifted[0]>=.13999 and abs(footprint(path)-.79)<EPS,"fixed asset route/support")
    speed,grav,hz=stock_launch(raw["game/player.gd"],raw["project.godot"])
    results={}
    for name,(x,z),expected_tick in (("porch_center",(0,4.4),None),("fascia",(0,5.52),7),
                                     ("lintel",(0,3.11),7),("waiting",(2.55,.65),None)):
        ft=height((x,z))
        flights=[ft+H+(speed*n/hz)-(grav/(hz*hz))*(n*(n-1)/2) for n in range(61)]
        true={k:min(y for t in m if (y:=ray_floor((x,z),t)) is not None and y>ft+H+EPS) for k,m in full.items()}
        before,bt=top_contact_proxy((x,z),old["proxies"])
        after,nt=top_contact_proxy((x,z),new["proxies"])
        after_tick=next((n for n,v in enumerate(flights) if v>=after),None)
        need(after_tick==expected_tick and all((v<=max(flights))==(expected_tick is not None) for v in true.values()),
             "binary underside and capsule disagree")
        if name=="porch_center":
            need(bt=="porch roof" and abs(before-2.506)<EPS and abs(after-2.9899)<EPS and
                 before<max(flights)<min(true.values()),"source false head obstruction not replicated")
        if expected_tick is not None:
            need(all(abs(v-after)<.001 for v in true.values()),"actual retained stop diverges")
        results[name]={"fixed_old_tag":bt,"fixed_old_contact_m":round(before,6),"fixed_new_tag":nt,
                       "fixed_new_contact_m":round(after,6),"actual_downward_faces_m":{k:round(v,8) for k,v in true.items()},
                       "unobstructed_top_m":round(max(flights),6),"first_new_contact_tick":after_tick}
    negatives={}
    # Different failure classes than the original proof: true ray support,
    # downstream body intrusion, stale porch and missing real near canopy.
    try:footprint([[0,8.46],[0,5.4]])
    except ValueError:negatives["toe_disc_overhang"]="rejected"
    else:raise ValueError("stretched toe accepted")
    need(direct_clearance([0,.65],[0,-1.20],[],new["proxies"])[0]<0,"unsafe reception excursion")
    negatives["reception_route_padding_loss"]="rejected"
    need(top_contact_proxy((0,4.40),old["proxies"])[0]<2.91,"stale stock porch accepted")
    negatives["stock_broad_box_breaks_modeled_jump"]="rejected"
    lo,hi=comp["porch front fascia"]
    deleted,_=box_cmp(full["near"],lo,hi)
    try:box_cmp([t for i,t in enumerate(full["near"]) if i not in deleted],lo,hi)
    except ValueError:negatives["single_lod_skin_missing"]="rejected"
    else:raise ValueError("fascia absent in one LOD accepted")
    need(holds((folder/"README.md").read_text()),"native acceptance hold")
    print(json.dumps({"scope":"independent source-only binary and paired-clinic proxy review",
       "stock_commit":SRC,"author_contract_sha256":CONTRACT_SHA,"shared_closed_cuboids":sorted(comp),
       "unchanged_nonporch_proxies":18,"fixed_shapes_unchanged_across_visual_lod":21,
       "routes":data,"fixed_min_walk_witness_m":round(fixed[0],8),"fixed_widened_axis_witness_m":round(shifted[0],8),
       "all_route_support_reserve_m":footprint(path),"modeled_jump":results,"refused":negatives,
       "defers_if_required_near_unavailable":True,"native_forecourt_or_collision_verified":False,
       "a35_or_runtime_budget_verified":False,"apk_authorized":False},indent=2,sort_keys=True))


if __name__=="__main__":
    main(*sys.argv[1:])
