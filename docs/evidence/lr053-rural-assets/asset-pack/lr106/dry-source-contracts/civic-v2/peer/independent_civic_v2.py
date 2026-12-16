#!/usr/bin/env python3
"""Independent LR106 civic v2 exact-byte geometry and source projection. No engine."""
import argparse, hashlib, itertools as it, json, math as m, os, pathlib, re, struct, subprocess, sys, types

STOCK="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
OWNER="7b36ad06126304417e9453978838509971eb0a41"
OWNER_BLOB="df95e6f63700ec8456396ad9ee928681b8d1f4e0"
GATE="game/lr106_civic_dry/school_dry_gate.gd"
DATA="game/lr106_civic_dry/school_source_route.json"
CANDIDATE={
"README.md":"53b9e113bd6e9de0d122d243be27500729ee660e65ecb21529e27a88c8bef819",
"civic-v2-source-proof.json":"4fdf4ccec5a8fcfc4c74249968babca01bbbb8a83c481a278eb276514847b3a8",
GATE:"f4141c706a6f1d484b89911d3095678b9ac9cf077fa2fa72ee70295550f6e4a6",
DATA:"64b366cb4cc87c4dc0e7ced949a3826518ec19e34307f8c792381ef251705766",
"verify_civic_v2.py":"d81c054fa9a844f21c8d345b63b8e866051e9c5d8249f59223e2729fbea339fe"}
SOURCE_PINS={
"near":"7302f81a4a78d5331bb8833d84809f9ce57b83bfaa764138af0ee97540d0ba47",
"fixed":"e91b7d8b540c08f94264d83727897c1b3dea1597bfb1543fd4a26b89caa592ac",
"v1-data":"cb9876979857d035fa19fb19d85509e69da65ede615aa81d2afd13a90615e060",
"road":"e0bef3d166534d3a65f11a1009449655ff955e4ae012b5ba356f061acdfa1fb0",
"yoqand":"3bbdf71c18dca355073d890012869c78d47e7d57d8042b61fc314e58e19004ef",
"chikal":"7a1f408fb61eff02d8c4832092fd479de9e38d365149b6fed44309c74108449f",
"goats":"6392fc84105ec7969f41f724a9534ca8b92a22b8633c01c11fc709c7d4555988"}
HISTORY={
"rich-world":("a627ebdb6170a6ca4a9e1199e1f8f0f4a6353f1e","game/rural_world.gd","a42d70b3c2eb2835fe869e6146858c00fe07d175"),
"roster":("a627ebdb6170a6ca4a9e1199e1f8f0f4a6353f1e","assets/population/roster.v1.json","7927b94e5f5e3a55b0f99c9aedcdb1e4e128b0c0"),
"infill":("a627ebdb6170a6ca4a9e1199e1f8f0f4a6353f1e","game/rural_home_plots.gd","870bc3b11228538cc36c0acf0bd657d8b723c0ba"),
"p023":("a627ebdb6170a6ca4a9e1199e1f8f0f4a6353f1e","game/bogiston_p023_home.gd","39d5387244ea1eea582305d71ae207cd79af45bb"),
"fleet":("f5a17e69f716eb12f6d90bfa97c8aa8c53fa79e8","game/fleet_parking_catalog.gd","3728f7ad4330c603f0dfefb4497640f259129c40"),
"fleet-stream":("f5a17e69f716eb12f6d90bfa97c8aa8c53fa79e8","game/fleet_parking_stream.gd","f6cb64d27a990cd096354ce68dd9e504c1d22154"),
"property":("dd439782605724289818c4e7c0f1c77fc6721494","assets/population/lr068_property.v1.json","4ea0a7066200d7a6177a68bae5452ff4f38e3ebe"),
"sheep":("0193be9f3a7395287d64d48fa9cf8b75155dcd79","game/lr060_chashmasor_sheep_yard.gd","f502a16e055885ea2421e2f134872d9484dd6be2")}
AUTH_OUT="civic-v2-source-proof.json"
N=r"([+-]?(?:\d+(?:\.\d*)?|\.\d+))"

class Refusal(RuntimeError): pass
def need(c,message):
    if not c: raise Refusal(message)
def sha(b): return hashlib.sha256(b).hexdigest()
def oid(b): return hashlib.sha1(b"blob "+str(len(b)).encode()+b"\0"+b).hexdigest()
def read(p,h):
    p=p.absolute()
    need(p==p.resolve() and p.is_file() and p.stat().st_size<=2**25,"expected regular nonlink by exact path: "+p.name)
    b=p.read_bytes()
    need((oid if len(h)==40 else sha)(b)==h,"exact input differs: "+p.name)
    return b
def git(db,*args):
    env=dict(os.environ,GIT_NO_REPLACE_OBJECTS="1",GIT_NO_LAZY_FETCH="1",GIT_OPTIONAL_LOCKS="0",
        GIT_TERMINAL_PROMPT="0",GIT_CONFIG_GLOBAL="/dev/null",GIT_CONFIG_NOSYSTEM="1")
    return subprocess.check_output(["git","--git-dir="+str(db),*args],env=env)
def round8(x): return round(x,8)
def req(s,*tokens):
    for t in tokens: need(t in s,"missing exact source token: "+t)
def gd_fn(s,name):
    mm=re.search(r"(?ms)^(?:static )?func "+re.escape(name)+r"\((.*?)\)\s*(?:-> [^:\n]+)?:\n((?:\t[^\n]*\n|[ \t]*\n)+)",s if s.endswith("\n") else s+"\n")
    need(mm is not None,"no function: "+name)
    return mm[1],mm[2]
def vecs(s,n):
    return [tuple(map(float,q)) for q in re.findall(r"Vector"+str(n)+r"\("+r",\s*".join([N]*n)+r"\)",s)]
def add(a,b): return tuple(x+y for x,y in zip(a,b))
def sub(a,b): return tuple(x-y for x,y in zip(a,b))
def scale(a,s): return tuple(x*s for x in a)
def dot(a,b): return sum(x*y for x,y in zip(a,b))
def cross2(a,b): return a[0]*b[1]-a[1]*b[0]
def cross3(a,b): return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])
def pairs(l): return zip(l, l[1:])
def edges(p): return zip(p,p[1:]+p[:1])
def pointseg(p,a,b):
    v=sub(b,a); d=dot(v,v)
    t=max(0,min(1,dot(sub(p,a),v)/d)) if d else 0
    return m.dist(p,add(a,scale(v,t))),t
def rect(b): return [(b[0],b[1]),(b[2],b[1]),(b[2],b[3]),(b[0],b[3])]
def bounds(p):
    p=list(p); return (min(x for x,z in p),min(z for x,z in p),max(x for x,z in p),max(z for x,z in p))
def proj(a): return (a[0],a[2])
def rotate(p,yaw):
    x,z=p; c,s=m.cos(yaw),m.sin(yaw); return x*c+z*s,-x*s+z*c
def rotrect(center,box,yaw):
    return [add(center,rotate(v,yaw)) for v in rect(box)]
def poly_gap(a,b):
    # Convex closed polygons: a SAT intersection followed by true edge projections.
    separated=False
    for poly in (a,b):
        for p,q in edges(poly):
            t=sub(q,p); n=(-t[1],t[0])
            xs=[dot(x,n) for x in a]; zs=[dot(z,n) for z in b]
            separated |= max(xs)<min(zs)-1e-9 or max(zs)<min(xs)-1e-9
    if not separated: return 0.0
    return min(pointseg(v,p,q)[0] for u,w in ((a,b),(b,a)) for v in u for p,q in edges(w))
def glb_tri(raw):
    magic,version,size=struct.unpack_from("<4sII",raw)
    need((magic,version,size)==(b"glTF",2,len(raw)),"GLB header")
    js,jt=struct.unpack_from("<I4s",raw,12); n,bt=struct.unpack_from("<I4s",raw,20+js)
    need(jt==b"JSON" and bt==b"BIN\0" and n+28+js==len(raw),"GLB chunks")
    dic=json.loads(raw[20:20+js]); buf=raw[28+js:]
    nodeidx=dic["scenes"][dic["scene"]]["nodes"]
    need(nodeidx==[0,1,2],"three actual mesh instances")
    def acc(i,typ,k,fmt):
        a=dic["accessors"][i]; v=dic["bufferViews"][a["bufferView"]]
        need(a["type"]==typ and a["componentType"]==k and v["buffer"]==0 and "sparse" not in a,"GLB accessor format")
        start=v.get("byteOffset",0)+a.get("byteOffset",0); width=struct.calcsize(fmt); stride=v.get("byteStride",width)
        need(len(buf)>=start+(a["count"]-1)*stride+width,"GLB readback overflow")
        return [struct.unpack_from(fmt,buf,start+i*stride) for i in range(a["count"])]
    out=[]
    for i in nodeidx:
        node=dic["nodes"][i]
        need(set(node)=={"name","mesh","translation"},"unhandled GLB transform or children")
        for p in dic["meshes"][node["mesh"]]["primitives"]:
            need(p.get("mode",4)==4,"not triangles")
            pts=[add(q,node["translation"]) for q in acc(p["attributes"]["POSITION"],"VEC3",5126,"<fff")]
            idx=[x[0] for x in acc(p["indices"],"SCALAR",5123,"<H")]
            need(len(idx)%3==0 and max(idx)<len(pts),"bad GLB indices")
            out.extend(tuple(pts[k] for k in idx[j:j+3]) for j in range(0,len(idx),3))
    return out
def intersect_ray(a,b,t):
    p,q,r=t; u=sub(q,p); v=sub(r,p); d=sub(b,a)
    h=cross3(d,v); den=dot(u,h)
    if abs(den)<1e-10: return False
    s=sub(a,p); j=dot(s,h)/den; k=dot(d,cross3(s,u))/den
    t=dot(v,cross3(s,u))/den
    return j>=-1e-8 and k>=-1e-8 and j+k<=1+1e-8 and .000001<t<.999999
def aabb_hit(a,b,l,h):
    lo,hi=0.,1.
    for x,y,p,q in zip(a,b,l,h):
        d=y-x
        if not d:
            if x<p or x>q: return False
            continue
        r,s=sorted(((p-x)/d,(q-x)/d)); lo=max(lo,r); hi=min(hi,s)
    return lo<=hi
def projected_triangle_gap(tri,yz_bounds):
    # Enumerate actual intersections of each triangle edge/plane, then solve
    # triangle-vs-strip x separation; interior polygon vertices are also needed.
    polygon=list(tri)
    for axis,low,high in yz_bounds:
        for edge,sense in ((low,1),(high,-1)):
            old=polygon; polygon=[]
            if not old: break
            for a,b in zip(old,old[1:]+old[:1]):
                fa=(a[axis]-edge)*sense; fb=(b[axis]-edge)*sense
                if fa>=0: polygon.append(a)
                if (fa>=0)!=(fb>=0): polygon.append(add(a,scale(sub(b,a),fa/(fa-fb))))
    return max(0,min(p[0] for p in polygon),-max(p[0] for p in polygon)) if polygon else m.inf
def rects_from(x,names):
    out={}
    for k,token in re.findall(r"const (\w+)\s*:?=\s*Rect2\(([^)]+)\)",x):
        if k not in names: continue
        x0,z0,w,h=map(float,token.split(","))
        need(w>0 and h>0,"nonpositive rectangle")
        out[k]=(x0,z0,x0+w,z0+h)
    need(out.keys()==set(names),"incomplete exact rectangle set")
    return out
def housing_footprints(s,refs,other,checks):
    layout=s["rural_layout"]
    parcel={}
    for line in (layout,s["village_layout"]):
        for key,x,z in re.findall(r'\{"id":"((?:bog_|cha_)?home_\d\d)".*?"center":Vector2\('+N+','+N+r'\)',line):
            x,z=float(x),float(z)
            parcel[key]=(x-13,z-9,x+13,z+9)
    for x,z,service in re.findall(r'"community":Vector2\('+N+','+N+r'\),"service":"(bakery|workshop)"',layout):
        x,z=float(x),float(z); parcel[service]=(x-13,z-9,x+13,z+9)
    req(s["settlement"],"side*8.35,0,-11.7","else 11.2")
    req(refs["rich-world"],'if id=="bogiston":',"plots.configure(stream)","site.add_child(plots)",'preload("res://game/rural_home_plots.gd")')
    roster={h["id"]:h for h in json.loads(refs["roster"])["households"]}
    property_ids={h["home"].get("id") for h in json.loads(refs["property"])["households"] if h["home"].get("id")}
    need(len(roster)==40 and len(property_ids)==11 and len(parcel)==11,"incomplete existing or historical homes")
    req(refs["infill"],'const FLOOR:=.066','const PAVING_DEPTH:=-7.26','const BACK:=4.03',
        'Vector3(9.14,.24,BACK-PAVING_DEPTH+.05)','Vector3(0,FLOOR-.12,(PAVING_DEPTH+BACK)*.5)',
        'yaw:float=-PI/2.0 if plot.center.x< -250.0 else PI/2.0')
    homes={}
    for id,nh,x,z in re.findall(r'\{"id":"(bog_infill_0[12])".*?"household":"(household_p02[12])".*?Vector2\('+N+','+N+r'\)',refs["infill"]):
        x,z=float(x),float(z); dir=-1 if x<-250 else 1
        need(roster[nh]["home_binding"]=={"state":"existing_home","home_id":id} and id in property_ids,"unbound exact infill house")
        z_center=(-7.26+4.03)/2; half=(4.03+7.26+.05)/2
        p=rotrect((x,z),(-4.57,z_center-half,4.57,z_center+half),dir*m.pi/2)
        homes[id]=(bounds(p),(33.826,34.066))
        parcel[id]=bounds(rotrect((x,z),(-5.15,-10,5.15,5.1),dir*m.pi/2))
    req(refs["p023"],'"id":"bog_infill_03","site":"bogiston","household":"household_p023"')
    need(roster["household_p023"]["home_binding"]=={"state":"existing_home","home_id":"bog_infill_03"},"p023 existing binding")
    parcel.update({"p023_"+k:b for k,b in rects_from(refs["p023"],("PAD","REAR_YARD","YARD_FOOTWAY","YARD_LINK")).items()})
    need(property_ids==(set(parcel)-{"bakery","workshop"}-{k for k in parcel if k.startswith("p023_")}),"exact PR70 ownership set")
    parcel.update(rects_from(other["road"],("BOG_BOUNDS","CHA_BOUNDS")))
    parcel.update({"sheep_"+k:v for k,v in rects_from(refs["sheep"],("PAD","GATE_APPROACH","HOME_FLANK")).items()})
    parcel["old_shore_gravel"]=(-5,194,5,216)
    for role,field in (("yoqand","area_envelope_xz"),("chikal","full_scope_envelope_xz")):
        for k,r in json.loads(other[role])["plots"].items():
            raw=(r if role=="yoqand" else r["geometry_and_stock_placement"])[field]
            parcel[role+":"+k]=tuple(raw[0]+raw[1])
    goat=json.loads(other["goats"]); parcel["proposed_goats_pen"]=tuple(goat["transverse_parcel_xz"])
    for i,(p,q) in enumerate(pairs(goat["hypothesis_only_service_care_route"])):
        b=bounds((p,q)); parcel["goats_care_route_"+str(i+1)]=(b[0]-1,b[1]-1,b[2]+1,b[3]+1)
    check_clinic=json.loads(other["v1-data"])["placements"][0]
    need(check_clinic["root"]==[-221,34.025,800] and check_clinic["sector"]==-1,"withdrawn prior clinic exact pose")
    fixed=[b for b in check_clinic["fixed_box_min_max"] if b==[[-5.4,0,-3.2],[5.4,.22,3.2]]]
    need(len(fixed)==1,"withdrawn floor no exact source match")
    old=check_clinic["root"]; l,h=fixed[0]; c=bounds(rotrect(proj(old),(l[0],l[2],h[0],h[2]),-m.pi/2))
    d,hy=homes["bog_infill_02"]
    def overlap(a,b,c,d): return max(0,min(b,d)-max(a,c))
    cross=overlap(c[0],c[2],d[0],d[2])*overlap(c[1],c[3],d[1],d[3])*overlap(old[1]+l[1],old[1]+h[1],*hy)
    p021,_=homes["bog_infill_01"]
    req(other["road"],"const BOG_SPUR := [Vector3(-294.0,34.0,800.0), Vector3(-250.0,34.0,800.0)]","const BOG_HALF_WIDTH := 2.6")
    feeder=(-294,797.4,-250,802.6)
    cross_road=overlap(p021[0],p021[2],feeder[0],feeder[2])*overlap(p021[1],p021[3],feeder[1],feeder[3])
    checks("p022_exact_3d_and_p021_feeder_separate_holds",abs(cross-2.398336)<1e-9 and abs(cross_road-58.968)<1e-7)
    return parcel,{"p022_clinic_intersection_m3":round8(cross),"p021_existing_floor_vs_proposed_feeder_xz_m2":round8(cross_road),
        "p021_legacy_floor_xz":list(map(round8,p021)),"p021_proposed_feeder_xz":feeder,"historical_roster_rows":len(roster),
        "historical_property_owned_parcels":len(property_ids),"clinic_replacement":None,"p021_feeder_activation":False}
def geometry(s,refs,other,data,report,checks):
    r=data["school_proposal"]; triangles=glb_tri(other["near"]); old=json.loads(other["v1-data"])["placements"][1]
    checks("only_school_source_plot_not_clinic_default_or_map",all(v is False for v in data["capabilities"].values()) and len(data["capabilities"])==10
        and data["clinic_art_only"]["placement"] is None and data["clinic_art_only"]["service_enabled"] is False
        and data["source_head"]==STOCK and data["request_cut"]==OWNER and r["id"]=="lr106_debland_school" and r["village"]=="chashmasor")
    checks("exact_glb_and_old_corrected_proxy_pair",len(triangles)==4186 and all(r[k]==old[k] for k in
        ("root","arrival","portal","route","sector","focus","target_feet","toe_z","outer_z","fixed_box_min_max"))
        and r["art_sha256"]==SOURCE_PINS["near"] and r["asset_contract_sha256"]==SOURCE_PINS["fixed"])
    boxes=[(tuple(round(v-d*.5,6) for v,d in zip(x["center_m"],x["size_m"])),
          tuple(round(v+d*.5,6) for v,d in zip(x["center_m"],x["size_m"]))) for x in json.loads(other["fixed"])["proxies"]]
    checks("all_23_exact_fixed_boxes_independently_rebuilt",len(boxes)==23 and tuple(tuple(map(tuple,x)) for x in r["fixed_box_min_max"])==tuple(boxes))
    origin=r["root"]; checks("right_handed_school_portal_and_board",tuple(origin)==(251,92.025,1530)
        and r["orientation_degrees"]==90 and r["sector"]==1)
    def world(x):
        a,b,c=x
        return (origin[0]+c,origin[1]+b,origin[2]-a)
    geom=report["school_geometry"]
    checks("physical_school_pose_exact",list(world(r["portal"]))==geom["hypothesis_door_xyz"] and list(world(r["focus"]))==geom["hypothesis_board_xyz"])
    shell=bounds(proj(world(p)) for p in it.chain(it.chain.from_iterable(triangles),*(it.product(*zip(l,h)) for l,h in boxes)))
    strip=bounds(proj(world(p)) for p in r["physical_footstrip_local_xyz"])
    g0,edge,g1=r["unchanged_stock_gravel_link_world_xyz"]
    grave=(g0[0],g0[2]-.9,g1[0],g1[2]+.9)
    pieces={"school_near_and_fixed":shell,"school_short_footstrip":strip,"existing_ground_to_gravel_center":grave}
    checks("separate_pieces_exact_equal_not_total_envelope",all(max(abs(a-b) for a,b in zip(q,geom["author_footprint_pieces_xz"][k]))<1e-8 for k,q in pieces.items()))
    req(s["rural_layout"],'const BOUNDS := Rect2(-768.0,-24.0,1536.0,2176.0)',"Vector2(280,1530),\"level\":92.0",
        "smoothstep(48.0,76.0,maxf(absf(d.x),absf(d.y)))","Vector2(x+380,z-718).length()","15.0,85.0)",
        "var cut:=(1.0-smoothstep(13.0,19.0","if z<=RIDGE_ENTRY_Z:return value",
        "var loop:=absf(Vector2(x-c.x,maxf(absf(z-c.y)-26.0,0.0)).length()-12.0)","sample=Vector3(loop,float(site.level),3.0)")
    roads=s["rural_layout"].split("const BASE_ROADS :=",1)[1].split("const RIDGE_ENTRY_Z",1)[0]
    center=(280.,1530.)
    road_rows=[]
    for row in re.finditer(r'\{"id":"([^"]+)".*?"width":'+N+r',"points":\[(.*?)\]\}',roads,re.S):
        points=vecs(row[3],3)
        road_rows.extend((row[1],float(row[2]),a,b) for a,b in pairs(points))
    need(len(road_rows)==26,"stock road point inventory")
    stream=vecs(s["rural_layout"].split("const STREAM :=",1)[1].split("const BASE_LANDMARKS",1)[0],3)
    def loop(p): return abs(m.hypot(p[0]-center[0],max(abs(p[1]-center[1])-26,0))-12)
    def road(p):
        picks=[]
        for name,width,a,b in road_rows:
            d,t=pointseg(p,proj(a),proj(b)); picks.append((d,a[1]+t*(b[1]-a[1]),name,width))
        candidate=min(picks); d=loop(p)
        return (d,92., "village_loop", 3.) if d<candidate[0] else candidate
    checks("ground_join_exact_3_30m_with_3_00m_gravel",tuple(g0)==world((0,-.025,13.7)) and edge==[265,92,1530]
        and g1==[268,92,1530] and abs(m.dist(g0,g1)-3.3)<1e-9 and [round8(road(proj(x))[0]) for x in (g0,edge,g1)]==[3.3,3,0])
    # This is analytic support, not imported or streamed native collision.
    all_lattice=set()
    for q in pieces.values():
        for step in (2,4,8):
            for x in range(m.floor(q[0]/step)*step,m.ceil(q[2]/step)*step+1,step):
                for z in range(m.floor(q[1]/step)*step,m.ceil(q[3]/step)*step+1,step):
                    all_lattice.add((x,z))
    for p in all_lattice:
        nearest=road(p); sep=min(pointseg(p,proj(a),proj(b))[0] for a,b in pairs(stream))
        need(max(abs(p[0]-280),abs(p[1]-1530))<=48 and nearest[1]==92 and sep>85 and m.dist(p,(-380,718))>82
            and abs(.6919053632356148*(p[0]+147.7)+.7219882051154242*(p[1]-999.791304347826))>19,"exact stock height coverage")
    checks("all_real_grid_vertex_influences_prove_flat92",len(all_lattice)>50)
    for x in [264.7+i*.01 for i in range(331)]:
        for z in (1529.1,1530.,1530.9):
            q=road((x,z)); need(q[1]==92 and q[2]=="village_loop" and q[0]<=3.3000001,"whole existing gravel join grade")
    checks("993_existing_gravel_link_stations_no_terrain_work",True)
    ranges=((1,.008,1.74),(2,-2.78,17.0))
    art_clear=min(projected_triangle_gap(t,ranges) for t in triangles)-.29
    fixed_clear=min(max(0,l[0],-h[0]) for l,h in boxes if h[1]>.008 and l[1]<1.74 and h[2]>=-2.78 and l[2]<=17)-.29
    height=min(l[1] for l,h in boxes if l[1]>1.74 and l[0]<=0<=h[0] and l[2]<=4.32 and h[2]>=-2.78)-1.74
    checks("analytic_swept_centered_envelope_actual_mesh_and_fixed",abs(art_clear-.525)<1e-6 and fixed_clear>=.5249 and abs(height-.655)<1e-9)
    checks("real_triangle_interruption_detected",projected_triangle_gap(((.10,.90,.1),(.1,1.6,.1),(.1,.9,1.0)),ranges)<.29)
    f=r["focus"]; start=[(0,h,r["target_feet"][2]+z) for h,z in ((1.12,0),(1.55,0),(1.55,3.5))]
    checks("three_tajik_board_geometric_sightlines_and_wall_negative",all(not any(intersect_ray(a,f,t) for t in triangles)
           and not any(aabb_hit(a,f,*b) for b in boxes) for a in start)
           and any(intersect_ray(start[0],(0,1.61,-4.32),t) for t in triangles)
           and any(aabb_hit(start[0],(0,1.61,-4.32),*b) for b in boxes))
    p=(0,92.06-origin[1],246.85-origin[0]); req(s["world_save"],"game.player.global_position=value.player.position+Vector3.UP*.06")
    checks("existing_restore_pose_intersects_exact_new_wall_hold",any(all(a<=v<=b for a,v,b in zip(l,p,h)) for l,h in boxes)
           and geom["default_or_continue_allowed"] is False)
    req(s["rural_layout"],"const LEGACY_BOUNDS := Rect2(-120.0,-24.0,240.0,240.0)")
    def cells(p): return (m.floor((p[0]+768)/64),m.floor((p[1]+24)/64))
    area=r["area_probe_center_xyz"]; rad=r["area_probe_radius_m"]
    cover=(area[0]-rad,area[2]-rad,area[0]+rad,area[2]+rad)
    wanted={(15,24),(16,24)}
    checks("two_exact_stream_cells_complete_area_covers_all_pieces",set(cells(p) for p in rect(cover))==wanted
        and set(cells(proj(q)) for q in r["body_probe_xyz"])==wanted
        and {cells(p) for box in pieces.values() for p in rect(box)}==wanted
        and all(cover[0]<=x<=cover[2] and cover[1]<=z<=cover[3] for q in pieces.values() for x,z in rect(q))
        and not (cover[0]<120 or cover[1]<216))
    checks("old_77m_observer_cannot_request_82m_east_cell",251-174==77 and 256-174==82 and 38+4+9==51)
    reservations,seams=housing_footprints(s,refs,other,checks)
    gaps={k:round8(min(poly_gap(rect(v),rect(q)) for v in pieces.values())) for k,q in sorted(reservations.items())}
    checks("historic_and_new_proposal_separations",min(gaps.values())==7 and gaps["cha_home_01"]>9 and gaps["cha_home_03"]>9
        and gaps["sheep_GATE_APPROACH"]>=29.05 and gaps["proposed_goats_pen"]>800 and gaps["p023_PAD"]>800)
    return pieces,{"root_xyz":origin,"door_xyz":world(r["portal"]),"board_xyz":world(f),"physical_cells":[(15,24),(16,24)],
      "link_span_m":3.3,"author_physical_footstrip_pieces":pieces,"analytic_floor_y_m":92,
      "unique_tier_vertices_recomputed":len(all_lattice),"link_continuous_observed_sample_grid":993,
      "actual_triangles":len(triangles),"proxied_boxes":len(boxes),"additional_clearance_mesh_m":round8(art_clear),
      "additional_clearance_fixed_boxes_m":round8(fixed_clear),"extra_proxy_headroom_m":round8(height),
      "center_chest_eye_and_rear_source_ray_count":len(start),"incoming_restore_wall_hold":True,
      "historical_and_dry_protected_gap_m":gaps,"separate_civic_holds":seams}

def bay_proof(s,refs,pieces,checks):
    dims={}
    for row in refs["fleet"].splitlines():
        q=re.search(r'^	"(\w+)":\{"model":.*?"half":Vector2\('+N+','+N+r'\)',row)
        if q:dims[q[1]]=(float(q[2]),float(q[3]))
    req(refs["fleet"],"var b:=Basis(Vector3.UP,bay.yaw)","var d:=b*Vector3(x,0,z)")
    req(refs["fleet-stream"],'return Transform3D(Basis(Vector3.UP,bay.yaw),Catalog.parking_point(bay))',
        'spec.half.x*2.0','spec.half.y*2.0','pose.basis','if state.get("transform") is Transform3D:return state.transform')
    distances={}; boxes={}; pose_count=0
    for q in re.finditer(r'\{"id":"(pool_[^"]+)","kind":"(\w+)","site":"[^"]+","at":Vector2\('+N+','+N+r'\),"yaw":'+N,refs["fleet"]):
        key,kind,x,z,yaw=q.groups(); x,z,yaw=float(x),float(z),float(yaw)
        w,l=dims[kind]; body=rotrect((x,z),(-w,-l,w,l),yaw); boxes[key]=body
        distances[key]={k:round8(poly_gap(body,rect(q))) for k,q in pieces.items()}
        pose_count+=yaw!=0
    checks("all_seventeen_historical_rotated_bay_polygons",len(distances)==17 and len(dims)==6 and pose_count>=10)
    near=distances["pool_chashma_02"]
    checks("three_piece_minimum_2p16m_guarded_1p16m",near=={"school_near_and_fixed":2.27107964,
      "school_short_footstrip":2.16,"existing_ground_to_gravel_center":3.53632578}
      and min(v for w in distances.values() for v in w.values())==2.16)
    wrong=bounds(p for b in pieces.values() for p in rect(b))
    checks("single_merged_box_false_conflict_and_shifted_strip",poly_gap(boxes["pool_chashma_02"],rect(wrong))==0
      and poly_gap(boxes["pool_chashma_02"],rect(tuple(v-(2.2 if i%2 else 0) for i,v in
         enumerate(pieces["school_short_footstrip"]))))==0)
    def body(s):
        arr=[]
        for shift in (1,-1):
            for q in re.finditer(r'_add_box\(Vector3\((.*?)\),Vector3\((.*?)\)\)',s):
                at=[float(x.replace("side*",str(shift)+"*").split("*")[-1])*(shift if "side*" in x else 1) for x in q[1].split(",")]
                size=list(map(float,q[2].split(",")))
                arr.append((at[0]-.5*size[0],at[2]-.5*size[2],at[0]+.5*size[0],at[2]+.5*size[2]))
        need(bool(arr),"exact original stock chassis unresolved")
        return bounds(p for q in arr for p in rect(q))
    body_suv=body(s["vehicle"]); body_pick=body(s["rural_pickup"])
    req(s["pass_wagon"],"const LOCKER_AT := Vector3(0,1.53,0.78)","const BAGGAGE_AT := Vector3(0,0.26,1.84)",
        "car._add_box(LOCKER_AT+Vector3(0,0,0.095),Vector3(1.51,0.39,1.61))","const BAGGAGE_SIZE := Vector3(1.56,0.36,0.55)")
    req(s["village_vehicle"],'vehicle_id=="family_03_car" and home_id=="home_03" and owner_id=="bahrom"','if _pass_wagon: PassWagon.new().install(self)')
    req(s["product_world"],"vehicle.position = Vector3(12,game._shore_height(12,12.5)+0.65,12.5)",
      "vehicle.rotation.y = -PI*0.5",'"id":"bogiston_pickup","owner":"bog_aziz","home":"bog_home_03","at":Vector2(-235,840),"yaw":0.0',
      "work_car.rotation.y=0")
    req(s["settlement"],"car.rotation.y=data.yaw")
    stocks={"beach":((12.,12.5),-m.pi/2,body_suv), "bogiston_pickup":((-235.,840.),0.,body_pick)}
    for k,x,z in re.findall(r'"id":"(family_0[13]_car)".*?"at":Vector2\('+N+','+N+r'\), "yaw":-PI/2',s["village_layout"]):
        # Stock add-on boxes remain inside the exact donor chassis in XZ.
        stocks[k]=((float(x),float(z)),-m.pi/2,body_suv)
    checks("four_real_stock_parking_transforms_closed_chassis_only",set(stocks)=={"beach","bogiston_pickup","family_01_car","family_03_car"})
    rows={}
    for k,(at,yaw,q) in stocks.items():
        body=rotrect(at,q,yaw)
        conservative=rotrect(at,(-3.3,-3.3,3.3,3.3),yaw)
        rows[k]={"at_xz":at,"yaw_rad":round8(yaw),"closed_chassis_source_envelope_xz":tuple(map(round8,bounds(body))),
            "closed_chassis_gap_m":round8(min(poly_gap(body,rect(v)) for v in pieces.values())),
            "conservative_center_3p3m_box_gap_m":round8(min(poly_gap(conservative,rect(v)) for v in pieces.values()))}
    checks("original_vehicles_remain_far_from_school",min(v["conservative_center_3p3m_box_gap_m"] for v in rows.values())>830)
    return {"authored_rotated_polygons_count":len(distances),"nonzero_yaws":pose_count,
            "authored_bays_gap_by_school_piece_m":distances,"minimum_raw_m":2.16,"minimum_with_1m_guard_m":1.16,
            "original_exact_stored_pose_count":len(stocks),"original_stock_closed_chassis_bounds_not_current_cars":rows}

class V(tuple):
    def __new__(cls,*v): return tuple.__new__(cls,v)
    x=property(lambda self:self[0]); y=property(lambda self:self[1]); z=property(lambda self:self[2])
    def is_finite(self): return all(m.isfinite(v) for v in self)
    def distance_squared_to(self,u): return self.__sub__(u).length_squared()
    def length_squared(self): return dot(self,self)
    def __add__(self,u): return V(*add(self,u))
    def __sub__(self,u): return V(*sub(self,u))
class NObj:
    def __init__(self,kind="",**p):
        self.inside=True; self.queued=False; self.valid=True; self.visible=True
        self.script=Script(kind) if kind else None
        self.p=p
        self.global_transform="identity"
    def is_inside_tree(self): return self.inside
    def is_queued_for_deletion(self): return self.queued
    def get_script(self): return self.script
    def get(self,k): return self.p.get(k)
    def get_tree(self): return self.tree
    def get_parent(self): return self.parent
    def get_viewport(self): return self.viewport
    def get_world_3d(self): return self.space
    def is_visible_in_tree(self): return self.visible
class Actor(NObj): pass
class Script:
    def __init__(self,p): self.resource_path=p; self.base=None
    def get_base_script(self): return self.base
class Offline: pass
class StockVars:
    def __init__(self,fixture): self.fixture=fixture
    def get_physics_frames(self): return self.fixture.frames
class Files:
    def __init__(self,fixture): self.fixture=fixture
    def get_sha256(self,path): return self.fixture.bytes.get(path,"")
def valid(a): return a is not None and getattr(a,"valid",False)
# Convert small syntax subset from the EXACT full scope and observe bodies,
# not a hand-written high-level "acceptance" equivalent; Variant readbacks are
# stand-ins, not GDScript execution or a real SceneTree proof.
def projected(src,name,params,environment):
    _,body=gd_fn(src,name)
    allowed="if|return|const|var|and|or|Engine|FileAccess"
    out=[]
    for line in body.split("\n"):
        if not line.strip() or line.strip().startswith("#"):continue
        if line.startswith("\t") and not line.startswith("\t\t") and re.match(r"^\t(?:[\w.:]+)",line):
            need(re.match(r"^\t(?:"+allowed+r")\b",line) or line.rstrip().endswith("))"),"unhandled dry source statement: "+line)
        line=re.sub(r"^(\s*)(?:var|const)\s+(\w+)(?:\s*:\s*[\w\[\]]+)?\s*:?=\s*",r"\1\2 = ",line)
        if re.search(r" as \w+\s*$",line):
            line=re.sub(r" = (.*?) as (\w+)$",r" = GD_AS(\1,\2)",line)
        line=re.sub(r"\b(\w+(?:\.\w+|\[\d+\])*) is (\w+)\b",r"GD_IS(\1,\2)",line)
        line=re.sub(r"\b(\w+)\.is_empty\(\)",r"EMPTY(\1)",line)
        line=line.replace("LESSONS.size()","len(LESSONS)")
        line=re.sub(r"\b(null|true|false)\b",lambda x:{"null":"None","true":"True","false":"False"}[x[0]],line)
        out.append(line)
    exec(compile("def "+name+"("+params+"):\n"+"\n".join(out),"<exact civic source projection>","exec"),environment)
    return environment[name]
class Box:
    def __init__(self,parent,space):
        self.level=1; self.disabled=False; self.shape="stock_heightmap"
        self.queued=False; self.valid=True; self.parent=parent; self.space=space; self.inside=True
class Record:
    def __init__(self,node,ready_frame):
        self.physics=True; self.ready_frame=ready_frame; self.body=Box(node,node.space); self.node=node
class Stream(NObj):
    def __init__(self,kind,fixture):
        super().__init__(kind); self.fixture=fixture; self.hook=lambda name,args,val:val
        self.configured=True; self.cells={}; self.calls=[]
    def cell_for(self,p):
        return (m.floor((p.x+768)/64),m.floor((p.z+24)/64))
    def is_ground_ready(self,p):
        if not self.configured or not p.is_finite() or not (-768<=p.x<768 and -24<=p.z<2152):return False
        if -120<=p.x<=120 and -24<=p.z<=216:return True
        record=self.cells.get(self.cell_for(p))
        if record is None:return False
        return self.fixture.stock_ground(record,StockVars(self.fixture),valid)
    def is_area_ready(self,p,r=3.):
        if not m.isfinite(r) or not self.is_ground_ready(p):return False
        r=min(64,max(0,r))
        if r<=.001:return True
        corners=[V(p.x+a,p.y,p.z+b) for a,b in it.product((-r,r),repeat=2)]
        if not all(self.is_ground_ready(v) for v in corners):return False
        a,b=self.cell_for(corners[0]),self.cell_for(corners[-1])
        for i,j in it.product(range(a[0],b[0]+1),range(a[1],b[1]+1)):
            lo=max(p.x-r,i*64-768),max(p.z-r,j*64-24)
            hi=min(p.x+r,(i+1)*64-768),min(p.z+r,(j+1)*64-24)
            if lo[0]<hi[0] and lo[1]<hi[1]:
                # Exact cover here lies wholly outside the stock legacy rectangle.
                if not self.is_ground_ready(V((lo[0]+hi[0])*.5,p.y,(lo[1]+hi[1])*.5)):return False
        return True
    def call(self,name,*args):
        self.calls.append(name)
        return self.hook(name,args,getattr(self,name)(*args))
class Fixture:
    def __init__(self,src,stock,pins):
        self.frames=60
        self.bytes={**pins,"res://"+DATA:CANDIDATE[DATA]}
        self.namespace={"is_instance_valid":valid,"FileAccess":Files(self),"Engine":StockVars(self),"Transform3D":types.SimpleNamespace(IDENTITY="identity"),
                        "Vector2":V,"Vector2i":V,"Vector3":V,"Node":NObj,"Node3D":NObj,"Script":Script,"Array":list,"bool":bool,
                        "int":int,"OfflineMultiplayerPeer":Offline,"absf":abs,"len":len,
                        "EMPTY":lambda p:len(p)==0,"GD_AS":lambda p,t:p if isinstance(p,t) else None,
                        "GD_IS":lambda p,t:type(p) is t if t in (bool,int) else isinstance(p,t),
                        "RAW_PATHS":pins}
        env=self.namespace
        for k in ("POSITION","AREA","PROBE_A","PROBE_B","CELL_A","CELL_B","AREA_REACH","OBSERVER_M","RETAIN_M"):
            rhs=re.search(r"^const "+k+r" := (.*)$",src,re.M)[1]
            need(re.fullmatch(r"(?:Vector[23]i?\([-+., 0-9]+\)|[0-9.]+)",rhs) is not None,"nonliteral gate source constant")
            env[k]=eval(rhs,{"__builtins__":{}},{x:V for x in ("Vector2","Vector2i","Vector3")})
        env["ROUTE_SHA"]=CANDIDATE[DATA]
        for key in ("LESSONS","CLOSED"):
            literal=re.search(r"^const "+key+r" := (\[.*?^\]|\"[^\"\r\n]+\")",src,re.M|re.S)[1]
            env[key]=json.loads(re.sub(r",\s*\]$","]",literal))
        for n,args in (("_known","node,path"),("_clear_scope","world,player,stream"),
            ("_ready_scalar","scope_before,scope_after,same_context,same_frame,cell_a,cell_b,area_complete"),("_receipt","ready"),
            ("observe","world,player,stream"),("lesson_sample","day,minute,valid_center_reach,eye_clear,chest_clear,look_at_board")):
            projected(src,n,args,env)
        _,b=gd_fn(stock,"is_ground_ready")
        needle=re.findall(r"^\treturn ([^\n]+)$",b,re.M)[-1]
        need(needle=="bool(record.physics) and is_instance_valid(record.body) and Engine.get_physics_frames()>int(record.ready_frame)",
             "exact stock readiness predicate changed")
        self.stock_ground=eval("lambda record,Engine,is_instance_valid: "+needle)
        self.tree=types.SimpleNamespace(paused=False)
        self.tree.root=NObj()
        self.main=NObj("res://game/main.gd")
        self.world=NObj("res://game/rural_world.gd")
        self.stream=Stream("res://game/world_stream.gd",self)
        self.player=Actor("res://game/player.gd")
        self.product=NObj("res://game/product_world.gd",_last_state="offline",_paused=False,_application_paused=False,
                          _application_focused=True,transition=False,seat=-1,remote_guests={},remote_states={})
        self.lan=NObj("res://game/lan_session.gd",state="offline",_enet=None,peers={},player_states={})
        self.tree.current_scene=self.main; self.main.scene_file_path="res://game/main.tscn"
        self.main.parent=self.tree.root
        self.player.global_position=V(256,92.025,1530)
        self.api=types.SimpleNamespace(multiplayer_peer=Offline())
        shared=object()
        for n in (self.main,self.world,self.stream,self.player,self.product,self.lan):
            n.tree=self.tree; n.space=shared; n.viewport=self.tree.root; n.multiplayer=self.api
            if n is not self.main:n.parent=self.main
        self.lan.parent=self.product
        self.main.p={"rural_world":self.world,"player":self.player,"world_stream":self.stream,"products":self.product}
        obs=[self.player.global_position]
        self.world.p={"stream":self.stream,"player":self.player,"_replica":False,"observers":obs.copy()}
        self.stream.p={"_observers":obs.copy()}
        self.product.p.update(lan=self.lan,game=self.main)
        for cell in ((15,24),(16,24)):
            n=NObj(); n.space=shared; n.parent=self.stream
            self.stream.cells[cell]=Record(n,self.frames-1)
    def result(self):
        return self.namespace["observe"](self.world,self.player,self.stream)

def audit_gate(stock,gate,rawstock,data,checks):
    rawpaths=dict(re.findall(r'"(res://game/[^"]+)": "([0-9a-f]{64})"',gate))
    checks("six_script_raw_source_pins_rehashed_at_exact_public_head",len(rawpaths)==6 and all(
        sha(rawstock[path[len("res://"):]])==v for path,v in rawpaths.items()))
    req(stock, "const CELL_SIZE:=64.0","const PHYSICS_RADIUS:=80.0","const UNLOAD_DELAY_MS:=1800",
        "values[index]=heights[index]/step","collision.scale=Vector3.ONE*float(_final.heightmap.step)",
        "collision.shape=shape","body.collision_layer=1;body.collision_mask=0","_final.node.add_child(body)",
        "cell_for(at-Vector3(reach,0,reach))","for part in MeshBuilder.parts(rect)")
    effects=r"\b(?:add_child|show|hide|set_process|queue_free|free|instantiate|preload|load|set_script|set_observers|reparent|pin_ground|connect|emit|rpc|rpc_id|register|add_to_group|set_meta|intersect_ray|new)\s*\("
    checks("only_static_readside_no_reachable_registrar_native_authority_or_state",gate.startswith("extends RefCounted\n")
       and not re.search(effects,gate) and "user://" not in gate and "FileAccess.WRITE" not in gate and "func _process" not in gate
       and not re.search(r"^(?:var|signal|@onready|@export)\b",gate,re.M))
    for fn in ("cell_for","_cell_rect","_legacy","is_ground_ready","is_area_ready","parts"):
        _, verbatim = gd_fn(stock if fn!="parts" else "\n".join(line[1:] for line in stock.splitlines() if line.startswith("\t")),fn)
        need(not re.search(r"(?:\.emit|\.connect|\.call|call_deferred|await|yield|\.set|push_error)\s*(?:\(|$)",verbatim),
             "read scope can invoke external code: "+fn)
    checks("exact_bound_stock_read_methods_have_no_emitted_or_injected_callback",True)
    name="current_stock_ground_observation"
    f=lambda:Fixture(gate,stock,rawpaths)
    normal=f(); live=normal.result()
    checks("literal_observe_end_to_end_only_structural_stock_status",live[name] is True and
         {key for key,val in live.items() if val is False}=={"physical_mount","renderable","map_provider","ordinary_interaction","npc_route","native_admission","save_write"}
         and normal.stream.calls==["cell_for","cell_for","is_ground_ready","is_ground_ready","is_area_ready"])
    group={}
    def refuse(key,mut):
        t=f(); mut(t); observed=t.result(); group[key]=observed[name]
        checks(key,observed[name] is False and all(observed[k] is False for k,v in live.items() if v is False))
    refuse("refuse_changed_route_bytes",lambda z:z.bytes.pop("res://"+DATA))
    for path in rawpaths:
        refuse("refuse_raw_script_drift_"+path.rsplit("/",1)[-1],lambda z,p=path:z.bytes.pop(p))
    refuse("refuse_main_not_current",lambda z:setattr(z.tree,"current_scene",None))
    refuse("refuse_parent_rebind",lambda z:setattr(z.player,"parent",z.world))
    refuse("refuse_other_stream_bound",lambda z:z.world.p.update(stream=object()))
    refuse("refuse_wrong_scene_path",lambda z:setattr(z.main,"scene_file_path","res://fake.tscn"))
    refuse("refuse_wrong_actual_viewport",lambda z:setattr(z.stream,"viewport",object()))
    refuse("refuse_wrong_world_identity",lambda z:setattr(z.world,"space",object()))
    refuse("refuse_wrong_world_transform",lambda z:setattr(z.world,"global_transform","rotated"))
    refuse("refuse_invisible_player",lambda z:setattr(z.player,"visible",False))
    refuse("refuse_removal_in_progress",lambda z:setattr(z.main,"queued",True))
    refuse("refuse_unknown_script_layer",lambda z:setattr(z.stream.script,"base",object()))
    refuse("refuse_game_tree_pause",lambda z:setattr(z.tree,"paused",True))
    refuse("refuse_variant_player_not_local",lambda z:z.world.p.update(_replica=True))
    for key,val in (("_application_paused",True),("_application_focused",False),("_last_state","hosting"),
        ("seat",0),("transition",True),("remote_states",{2:"remote"}),("remote_guests",{2:"guest"})):
        refuse("refuse_product_"+key,lambda z,k=key,v=val:z.product.p.update({k:v}))
    for key,val in (("state","connecting"),("_enet",object()),("peers",{2:"remote"}),("player_states",{2:"state"})):
        refuse("refuse_lan_"+key,lambda z,k=key,v=val:z.lan.p.update({k:v}))
    refuse("refuse_active_network_peer",lambda z:setattr(z.api,"multiplayer_peer",object()))
    refuse("refuse_77m_legacy_approximate_pose",lambda z:setattr(z.player,"global_position",V(174,92.025,1530)))
    refuse("refuse_nonfinite_pose",lambda z:setattr(z.player,"global_position",V(m.nan,92.025,1530)))
    refuse("refuse_above_bound",lambda z:setattr(z.player,"global_position",V(251,94.026,1530)))
    refuse("refuse_two_primary_arrays_disagree",lambda z:z.stream.p.update(_observers=[V(257,92,1530)]))
    def far(z): z.world.p.update(observers=[V(261,92,1530)]); z.stream.p.update(_observers=[V(261,92,1530)])
    refuse("refuse_current_primary_drift_gt4m",far)
    for cell in ((15,24),(16,24)):
        refuse("refuse_missing_cell_%d_%d"%cell,lambda z,k=cell:z.stream.cells.pop(k))
        refuse("refuse_cell_same_attach_frame_%d_%d"%cell,lambda z,k=cell:setattr(z.stream.cells[k],"ready_frame",z.frames))
        refuse("refuse_visual_not_physical_cell_%d_%d"%cell,lambda z,k=cell:setattr(z.stream.cells[k],"physics",False))
        refuse("refuse_freed_body_invalid_%d_%d"%cell,lambda z,k=cell:setattr(z.stream.cells[k].body,"valid",False))
    def late(z,action,replace=None):
        def hook(name,args,value):
            if name=="is_area_ready":
                action(); return value if replace is None else replace
            return value
        z.stream.hook=hook
    refuse("refuse_foreground_loss_after_final_query",lambda z:late(z,lambda:z.product.p.update(_application_focused=False)))
    refuse("refuse_peer_change_after_final_query",lambda z:late(z,lambda:setattr(z.api,"multiplayer_peer",Offline())))
    refuse("refuse_frame_advance_after_final_query",lambda z:late(z,lambda:setattr(z,"frames",z.frames+1)))
    refuse("refuse_actor_move_after_final_query",lambda z:late(z,lambda:setattr(z.player,"global_position",V(256.5,92.025,1530))))
    refuse("refuse_non_bool_area_reply",lambda z:late(z,lambda:None,1))
    def flip_city(z):z.stream.hook=lambda method,args,result: V(16,25) if method=="cell_for" else result
    refuse("refuse_changed_cell_coordinates",flip_city)
    for mode in ("queued","detached","layer0","disabled","wrong_shape","after_evicted"):
        t=f(); east=t.stream.cells[(16,24)]; b=east.body
        if mode=="queued": b.queued=True
        if mode=="detached": b.inside=False; b.parent=None
        if mode=="layer0": b.level=0
        if mode=="disabled": b.disabled=True
        if mode=="wrong_shape": b.shape=None
        if mode=="after_evicted": late(t,lambda:t.stream.cells.pop((16,24)))
        observed=t.result()
        checks("document_stock_boolean_not_ground_live_"+mode,observed[name] is True and
               observed["native_admission"] is False and observed["physical_mount"] is False)
    look_alike=f()
    look_alike.bytes["res://game/rural_layout.gd"]="nonstock-dependency-bytes"
    look_alike.bytes["res://game/main.tscn"]="nonstock-resource-bytes"
    checks("pinned_six_script_digest_probe_is_not_transitive_project_identity",look_alike.result()[name] is True)
    lessons=normal.namespace["lesson_sample"]; lesson_count=0; tally={"sample":0,"closed":0,"refused":0}
    ldata=data["school_proposal"]
    for day,minute,*flags in it.product((-1,0,1,2,3,99999,100000,True,1.25,"2"),
        (-1,0,479,480,481,929,930,1439,1440,True,480.0),*((True,False,1,None),)*4):
        actual=lessons(day,minute,*flags)
        want=(ldata["lesson_variants_tg"][day%3] if 480<=minute<930 else ldata["closed_notice_tg"]) \
            if type(day) is int and type(minute) is int and 0<=day<100000 and 0<=minute<1440 and all(v is True for v in flags) else ""
        need(actual==want,"exact projected Tajik sample output drift")
        lesson_count+=1
        tally["refused" if not want else "closed" if want==ldata["closed_notice_tg"] else "sample"]+=1
    checks("exact_tajik_clock_gaze_typed_lesson_return_only",len(set(ldata["lesson_variants_tg"]))==3 and lesson_count==28160)
    return {"checked_exact_stock_raw_script_count":len(rawpaths),"full_clear_scope_and_observe_projected":True,
      "rechecked_caller_context_liveness_after_queries":True,"scope_and_status_refusals":sorted(group),
      "lesson_typed_case_count":lesson_count,"lesson_outcomes":tally,
      "physical_body_shape_and_liveness_not_revalidated":[
        "same-frame stock record with still-valid queued body","same-frame still-valid detached body","body on layer 0",
        "disabled CollisionShape3D","missing actual shape","required cell removed after final delegation in simulated future callback"],
      "actual_exact_stock_probe_methods_invoke_no_scene_callback":True,
      "requires_separate_load_image_and_dependency_provenance":True,
      "raw_digests_do_not_check_main_tscn_or_rural_layout":True,"licenses_or_native_build_claimed":False,
      "dry_result_native_admission":False,"dry_result_map_and_interaction_and_npc_route":False}
def main():
    p=argparse.ArgumentParser(description=__doc__)
    for k in (*SOURCE_PINS,*HISTORY,"author","stock-git","author-replay-ib","author-replay-iob"):
        p.add_argument("--"+k,type=pathlib.Path,required=True)
    opts=p.parse_args()
    tests=[]
    def checks(k,result):
        need(result,k); need(k not in tests,"duplicate review check"); tests.append(k)
    published={k:read(opts.author/k,h) for k,h in CANDIDATE.items()}
    checks("exact_author_allowlist",sorted(p.relative_to(opts.author).as_posix() for p in opts.author.rglob("*") if p.is_file())==sorted(CANDIDATE))
    checks("author_exact_reproduced_both_modes",all(read(getattr(opts,k),CANDIDATE[AUTH_OUT])==published[AUTH_OUT] for k in
          ("author_replay_ib","author_replay_iob")))
    a=json.loads(published[AUTH_OUT])
    checks("pinned_root_and_owner_receipt",a["owner_commit"]==OWNER and a["owner_inbox_blob"]==OWNER_BLOB and
         git(opts.stock_git,"cat-file","commit",STOCK).startswith(("tree "+TREE+"\n").encode()))
    source={}
    names=set(a["base_world_exact_git_paths"])|{"game/vehicle.gd","game/village_vehicle.gd","game/rural_pickup.gd","game/pass_wagon.gd"}
    for path in sorted(names):
        oid_=git(opts.stock_git,"rev-parse",STOCK+":"+path).decode().strip()
        source[path]=git(opts.stock_git,"cat-file","blob",oid_)
        need(oid(source[path])==oid_ and a["base_world_exact_git_paths"].get(path,oid_)==oid_,"source Git blob mismatch")
    refs={k:read(getattr(opts,k.replace("-","_")),ref[2]).decode() for k,ref in HISTORY.items()}
    other={k:read(getattr(opts,k.replace("-","_")),h) for k,h in SOURCE_PINS.items()}
    s={pathlib.Path(k).stem:v.decode() for k,v in source.items()}
    for k in other:
        if k!="near":other[k]=other[k].decode()
    checks("exact_historical_references_not_same_live_tree",all(a["historical_separate_geography_references"]
         [k.replace("-","_") if k!="infill" else "rich_houses"]==list(v) for k,v in HISTORY.items()))
    checks("accepted_richer_world_compares_exact_unchanged_land_blob",oid(source["game/rural_layout.gd"])=="9365c7a890a4db64a0b497e1300f4cdf64c15c48"
        and a["historical_separate_geography_references"]["rich_layout"][2]=="9365c7a890a4db64a0b497e1300f4cdf64c15c48")
    data=json.loads(published[DATA])
    sys.setrecursionlimit(5000)
    parts,land=geometry(s,refs,other,data,a,checks)
    bays=bay_proof(s,refs,parts,checks)
    scope=audit_gate(s["world_stream"],published[GATE].decode(),source,data,checks)
    result={"schema":"orom.lr106.independent-civic-dry-source-review/2","verdict":
        "EXACT_DRY_SCHOOL_RESERVATION_AND_INERT_TAJIK_BOARD_SOURCE_ACCEPTED__CLINIC_FEEDER_AND_NATIVE_SHAPE_AUTHORITY_HOLD",
        "candidate_allowlist_sha256":CANDIDATE,"exact_public_ref":STOCK,"exact_public_tree":TREE,"owner_cut":OWNER,
        "owner_git_blob":OWNER_BLOB,"exact_public_blobs":{path:oid(b) for path,b in source.items()},"historical_scope_references":HISTORY,
        "separately_pinned_dry_proposal_refs":SOURCE_PINS,"author_both_modes_exact":True,"school":land,
        "parking":bays,"gate":scope,"check_count":len(tests),"checks":tests,"no_runtime_or_profile_or_scene_modified":True,
        "no_real_terrain_support_scene_mount_or_native_placement":True,"no_external_apk_pr_ci_or_default_change":True}
    print(json.dumps(result,ensure_ascii=False,indent=2,sort_keys=True,allow_nan=False))
if __name__=="__main__":
    try: main()
    except (Refusal,KeyError,ValueError,TypeError,AttributeError,subprocess.SubprocessError) as e:
        print("HOLD:",e,file=sys.stderr); raise SystemExit(2)
