"""LR106 independent Debland dry geometry. No game, source writes or owner save."""
import argparse,collections,hashlib,itertools,json,math,os,re,struct,subprocess,sys,types
from pathlib import Path
import numpy as np

CODE="game/lr106_debland_housing/"
DATA=CODE+"debland_housing_v1.json"
GEOM=CODE+"debland_geometry_v1.json"
EVID="handoff/evidence.json"
EXPECTED={
 "README.md":"9d71d782814968343a004255902a9a49368021b21f665307e6c689999a2fb0e9",
 "debland_land.py":"85f1a2701db5a6995df1fe7e7f0d3026719b626d1702dd62aef4de28fe02429e",
 GEOM:"2ff44261b8115679591e8279867cf52bed545601c737212f520760d0fe0f9b3e",
 DATA:"808c839978822bfc5567c0215b97268aa44d94231162d93c6316a96903193254",
 "handoff/PLACEMENT.md":"9c9fbcb03daa9c573046e88fd7f3c966498211abb205e6f17fce146858351ef7",
 EVID:"abb7cad1f376ce5bbf9d4f4db43e4f8bbb501e2972a5778cf12c6e2495489dc0",
 "handoff/input-lock.json":"f1c8ff428c09ea2fed6f788f6102200451454ef66a93470a791609640c12ac85",
 "verify_debland.py":"f0ac2402432b97af85e14f2ed67d64217e468f158986c7791bc63686eb9bbde8"}
MATH=("orom-lr106-spatial-guard/spatial_math.py","b123ee06d07fe77ba1abd5d53dd9f673e695eb9ba237e426226223a6d6d35d1e")
BED=("orom-lr106-housing-peer/independent_housing.py","ba11c2d4b8b1160273e77851a8f5c6b11051b57f1b06a89d6afb72791d38da6e")
RAMP=("orom-lr106-chekal-peer/independent_chekal.py","95813e92da81e27ec71a21993c2382764c2f62824d78dc196fb09631fca3ae28")
SCHOOL=("orom-lr093-school-peer/independent_school_route.py","290cba7a787d74e12956ac3d929d01fc92f8330aa2c0456a377813e8782dc792")
TRAVEL3=("orom-lr106-travel-spine-v3/game/lr106_travel/travel_spine.gd","fcee7616a1f1bad7f27f58edede6dfdb2a176aff4d3d0a0f56a273a01f144b2f")
STOCK="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
NUM=r"[-+]?(?:\d+(?:\.\d*)?|\.\d+)"
EPS=1e-7
CENTER=(280.,1530.)


def need(ok,why):
    if not ok: raise ValueError(why)


def sha(b): return hashlib.sha256(b).hexdigest()
def blob(b): return hashlib.sha1(b"blob "+str(len(b)).encode()+b"\0"+b).hexdigest()


def load(p,pin,kind="sha256"):
    p=p.absolute()
    need(p==p.resolve() and p.is_file() and p.stat().st_size<20_000_000,"not exact bounds/plain "+str(p))
    b=p.read_bytes()
    need((blob(b) if kind=="git" else sha(b))==pin,"input pin mismatch "+str(p))
    return b


def module(shared,pair,name):
    p,sha0=pair
    b=load(shared/p,sha0)
    m=types.ModuleType(name);m.__file__=str(shared/p);sys.modules[name]=m
    exec(compile(b,str(shared/p),"exec"),m.__dict__,m.__dict__)
    return m


def git(db,*args):
    env={"PATH":"/usr/bin:/bin","LANG":"C","GIT_NO_REPLACE_OBJECTS":"1","GIT_CONFIG_NOSYSTEM":"1",
    "GIT_CONFIG_GLOBAL":"/dev/null","GIT_TERMINAL_PROMPT":"0","GIT_NO_LAZY_FETCH":"1","GIT_OPTIONAL_LOCKS":"0",
    "GIT_CONFIG_COUNT":"1","GIT_CONFIG_KEY_0":"protocol.allow","GIT_CONFIG_VALUE_0":"never"}
    return subprocess.check_output(["/usr/bin/git","--git-dir="+str(db),*args],env=env,timeout=10)


def find(s,p):
    m=re.search(p,s,re.S|re.M);need(m is not None,"missing stock landmark "+p[:100]);return m


def quote(s,*p):
    for x in p: need(x in s,"lost exact source support: "+x)


def nums(s): return tuple(map(float,re.findall(NUM,s)))
def vec(s,n=3): return [nums(x) for x in re.findall(r"Vector"+str(n)+r"\(([^()]*)\)",s)]
def xz(v): return (v[0],v[2])
def f32(x): return struct.unpack("<f",struct.pack("<f",x))[0]
def round8(v): return round(float(v),8)


def stock_input(db,lock):
    a=git(db,"cat-file","commit",STOCK)
    need(a.startswith(("tree "+TREE+"\n").encode()) and hashlib.sha1(b"commit "+str(len(a)).encode()+b"\0"+a).hexdigest()==STOCK,
         "exact #90 cut and public tree required")
    refs={**lock["stock_git_blobs"],**lock["stock_tree_shader_climate_git_blobs"],
      "game/rural_bridge.gd":"7acfd7b177413cae9a6c99e7fff92c9667d99560","game/rural_anchors.gd":"a5edddadcb965966cfd486ade0e2e18bea0a62e7",
      "game/vehicle.gd":"96a752486d3a60a50f44a5af59143af98a7de474", "game/rural_pickup.gd":"254bcdc6abe9c38d8010f5b68c7bf8f050178aca",
      "game/pass_wagon.gd":"55971268af2ceeab40c6d116965ea4bb2de60849"}
    d={}
    for k,key in refs.items():
        b=git(db,"cat-file","blob",STOCK+":"+k)
        need(blob(b)==key and git(db,"rev-parse",STOCK+":"+k).decode().strip()==key,"not exact #90 "+k)
        d[k]=b.decode()
    return d


def rect4(xz):
    a=np.asarray(list(xz)).reshape(-1,2)
    return [*map(float,a.min(0)),*map(float,a.max(0))]


def world(row,points):
    q=np.asarray(list(points),dtype=float);p=np.asarray(row["center_m"])
    need(row["yaw_degrees"]==90,"unexpected non-cardinal / wrong doorstep rotation")
    return q[:,[2,1,0]]*np.array([1.,1.,-1.])+p


def corners(lo,hi): return tuple(itertools.product(*zip(lo,hi)))


def sweep_math(bedlib,ramplib,row,kit,meshes,old,inventory):
    fixed=[(b["kind"],np.asarray(b["minimum"]),np.asarray(b["maximum"])) for b in kit["fixed_boxes"]]
    need([(k,list(lo),list(hi)) for k,lo,hi in fixed]==[(r["kind"],r["min"],r["max"]) for r in inventory["proxy_boxes"]],"unapproved mesh/proxy mapping")
    envelopes=[]
    for bed,box in zip(row["beds"],kit["bed_collision_boxes"]):
        c=np.array(bed["center_xz"]); e=np.array((bed["width"],bed["length"]))/2
        if bed.get("axis_yaw_degrees")==90:e=e[::-1]
        lo=np.array([c[0]-e[0],0.,c[1]-e[1]]); hi=np.array([c[0]+e[0],bed["top"],c[1]+e[1]])
        need(box["bed_id"]==bed["bed_id"] and np.allclose((lo,hi),box["bounds"],rtol=0,atol=EPS),"bad bed geometry/identity")
        for _,a,b in envelopes: need(not bedlib.box_contact(lo,hi,a,b),"two bed envelopes overlap")
        for k in ("near","far"):
            q=meshes[k]
            need(not q.contact(lo+[-.01,.016,-.01],hi+[.01,0.,.01]),"fixed original mesh intersects proposed bed")
            need(all(abs(q.support(x,z))<.006 for x in np.linspace(lo[0],hi[0],5) for z in np.linspace(lo[2],hi[2],5)),
                 "bed unsupported by exact dual mesh floor")
        envelopes.append((bed["bed_id"],lo,hi))
    need(len(envelopes)==3,"not three assigned physical bed plans")
    plaque=np.asarray(kit["plaque_box"])
    allboxes=fixed+envelopes+[("plaque",*plaque)]
    paving,slope=bedlib.strip_review(kit,row)
    step=bedlib.half_openings(paving,row,meshes["near"],meshes["far"])
    walking={q["bed_id"]:bedlib.route_cert(q,allboxes,meshes,paving) for q in row["beds"]}
    gate_x=row["gate_x"]; front=row["lot_front_z"]
    shut=("closed_gate",np.array((gate_x-.66,-.07,front-.07)),np.array((gate_x+.66,2.04,front+.07)))
    refused={}
    for label,boxes,raw in [("old_exact_near",allboxes,{**meshes,"near":old}),("closed_proxy",allboxes+[shut],meshes)]:
        try: bedlib.route_cert(row["beds"][0],boxes,raw,paving)
        except ValueError as e: refused[label]=str(e)
        else: raise ValueError("unsafe source control did not reject "+label)
    pts=[meshes[k].t.reshape(-1,3) for k in ("near","far","ramp")]
    pts += [np.asarray(corners(lo,hi)) for _,lo,hi in fixed+envelopes]
    pavers=np.asarray([p for z in kit["yard_paving_convex_slices"] for p in z["vertices"]])
    need(np.min(pavers[:,2])<front and abs(np.max(pavers[:,2])-row["shoulder_z"])<EPS,"four physical slope strips miss outer apron")
    # Interior parts of the same strips are already covered by solid_full_bounds.
    outer=[(x,0.,z) for x in (min(pavers[:,0]),max(pavers[:,0])) for z in (front,row["shoulder_z"])]
    parts={"solid_full_bounds":rect4(world(row,np.concatenate(pts))[:,[0,2]]),
       "shared_access_paving":rect4(world(row,outer)[:,[0,2]]),
       "household_sign_plaque":rect4(world(row,corners(*plaque))[:,[0,2]])}
    toe=world(row,[(gate_x,-.074,row["shoulder_z"])])[0]
    diag=row["stock_verge_route_xz"]
    need(np.allclose(toe[[0,2]],diag[0],rtol=0,atol=EPS) and abs(toe[1]-92.)<EPS,"dogleg starts away from the exact apron")
    for i,(a,b) in enumerate(zip(diag,diag[1:]),1):
        need(sum(abs(a[j]-b[j])>EPS for j in range(2))==1,"oblique unreviewed shortcut")
        x,z,xx,zz=rect4((a,b));parts[f"dogleg_{i}"]=[x-.5,z-.5,xx+.5,zz+.5]
    x,z=diag[-1]; hz=max(1504.,min(1556.,z));r=math.hypot(x-280.,z-hz)
    end=(280.+14.97*(x-280.)/r,hz+14.97*(z-hz)/r)
    x,z,xx,zz=rect4((diag[-1],end));parts["short_source_gravel_handoff"]=[x-.5,z-.5,xx+.5,zz+.5]
    return parts,diag+[list(end)],{"bed_sweeps":walking,"four_piece_paving":slope,"raised_steps":step,
       "ramp_actual_mesh_hull":ramplib.paired_phys(bedlib,row,kit,meshes["ramp"]),"refusals":refused}


class Plate:
    """Analytic check uses exact plateau dominance rather than copying author land evaluator."""
    def __init__(self,s):
        a=s["game/rural_layout.gd"]; w=s["game/world_stream.gd"]
        quote(a,"Rect2(-768.0,-24.0,1536.0,2176.0)","1.0-smoothstep(48.0,76.0,maxf(absf(d.x),absf(d.y)))",
          "absf(ground-stream.y)*2.4+9.0,15.0,85.0","absf(ground-road.y)*2.8+11.0,15.0,95.0",
          "Vector3(loop,float(site.level),3.0)","if z<=RIDGE_ENTRY_Z:return value","32 m range")
        quote(w,"const CELL_SIZE:=64.0","const GRID_STEPS:=[2.0,4.0,8.0,32.0]","if job.physics and regular:",
          "values[index]=heights[index]/step","collision.scale=Vector3.ONE*float(_final.heightmap.step)",
          "if regular:top=PackedInt32Array([a,a+1,a+xs.size(),a+1,a+xs.size()+1,a+xs.size()])")
        quote(s["game/rural_world.gd"],"absf", "Rural.VILLAGES")
        self.stream=vec(find(a,r"^const STREAM := \[(.*?)\nconst")[1])
        rows=find(a,r"^const BASE_ROADS := \[(.*?)\n\]")[1]
        self.routes=[(m[1],float(m[2]),vec(m[3])) for m in re.finditer(r'\{"id":"([^"]+)".*?"width":('+NUM+r'),"points":\[(.*?)\]\}',rows,re.S)]
        self.bridges=[(-147.7,999.791304347826,38.0,115.,120.),(-83.2352941176471,402.352941176471,68.,-80.,120.),
                      (-27.5704225352113,312.077464788732,38.,-45.,85.)]
        need(len(self.stream)==20 and len(self.routes)==4,"stock topological source changed")
    @staticmethod
    def p_lerp(p,a,b):
        x,z=p; u,v=b[0]-a[0],b[2]-a[2]
        t=max(0.,min(1.,((x-a[0])*u+(z-a[2])*v)/(u*u+v*v)))
        return math.hypot(x-(a[0]+t*u),z-(a[2]+t*v)),a[1]+t*(b[1]-a[1])
    @staticmethod
    def loop(p,c):
        return abs(math.hypot(p[0]-c[0],p[1]-min(max(p[1],c[1]-26.),c[1]+26.))-12.)
    def roads(self,p):
        for n,w,v in self.routes:
            for a,b in zip(v,v[1:]):yield (*self.p_lerp(p,a,b),w,n)
        yield (self.loop(p,CENTER),92.,3.,"debland_loop")
        yield (self.loop(p,(-250.,800.)),34.,3.,"chekal_loop")
    def streamdist(self,p): return min(self.p_lerp(p,a,b) for a,b in zip(self.stream,self.stream[1:]))
    @staticmethod
    def smooth(lo,hi,v):
        y=min(1.,max(0.,(v-lo)/(hi-lo))); return y*y*(3-2*y)
    def vertex_proof(self,p,step):
        x,z=p
        need(max(abs(x-280),abs(z-1530))<=48. and z<1792 and z>1400,"flat weight not exactly one")
        # Upstream noise is overwritten by the complete Debland terrace blend.
        need(math.hypot(x+380,z-718)>=82,"orchard after terrace can influence point")
        water,_=self.streamdist(p)
        need(water>85.,"unknown stream blend on claimed exact-flat vertex")
        d,y,w,_=min(self.roads(p),key=lambda u:u[0])
        need(abs(y-92.)<1e-12 or d>=w+max(15.,min(95.,abs(92.-y)*2.8+11.)),"nonflat road could affect grid vertex")
        need(all(math.dist(p,b[:2])>max(25,b[2]) for b in self.bridges),"unexcluded bridge cut")
        value=f32(92./step)*step if step==2 else f32(92.)
        need(value==92.,"unexpected physical/visual quantization")
        return value,water
    def counter_height(self,p):
        x,z=p
        need(214.<x<346. and 1460.<z<1604. and math.dist(p,self.bridges[0][:2])>25.,"unreviewed control domain")
        base=7.+max(z-180.,0)*.050
        u=(x-(math.sin(.0037*z)*95.-70.))/680.
        base+=min(1.4,abs(u))**2*(38.+z*.055)
        base+=math.sin(.009*x+.005*z)*7.+math.cos(.018*x-.011*z)*3.6+math.sin(.041*x+.019*z)*.75
        level=1.-self.smooth(48.,76.,max(abs(x-280.),abs(z-1530.)))
        y=base*(1.-level)+92.*level
        w,yg=self.streamdist(p)
        bank=1.-self.smooth(1.7,max(15.,min(85.,abs(y-yg)*2.4+9.)),w)
        y=(1.-bank)*y+bank*(yg-.30)
        d,road_y,r,_=min(self.roads(p),key=lambda q:q[0])
        slope=1.-self.smooth(r,r+max(15.,min(95.,abs(y-road_y)*2.8+11.)),d)
        out=(1.-slope)*y+slope*road_y
        burn=1.-self.smooth(1.8,4.5,w)
        return (1.-burn)*out+burn*min(out,yg-.42)
    def grids(self,b,step):
        a,z,xx,zz=b
        ix=range(math.floor((a+768)/step),math.floor((xx+768)/step)+1)
        iz=range(math.floor((z+24)/step),math.floor((zz+24)/step)+1)
        lower=[(i*step-768,j*step-24) for i in ix for j in iz]
        allpoints={ (x+dx,z+dz) for x,z in lower for dx,dz in itertools.product((0,step),repeat=2)}
        cell_ids=set();vertices={}
        for p in allpoints: vertices[p]=self.vertex_proof(p,step)[0]
        minstream=min(self.streamdist(p)[0] for p in allpoints)
        corners_clipped=0
        for x,z in lower:
            cell_ids.add(((x+768)//64,(z+24)//64))
            ax,az,bx,bz=max(x,a),max(z,b[1]),min(x+step,xx),min(z+step,zz)
            diag=x+z+step
            clipped=[(c,d) for c in (ax,bx) for d in (az,bz)]
            clipped += [(c,diag-c) for c in (ax,bx) if az<=diag-c<=bz]
            clipped += [(diag-d,d) for d in (az,bz) if ax<=diag-d<=bx]
            for px,pz in clipped:
                u,v=(px-x)/step,(pz-z)/step
                q=vertices[(x,z)]
                r=vertices[(x+step,z)]
                s=vertices[(x,z+step)]
                t=vertices[(x+step,z+step)]
                h=q*(1-u-v)+r*u+s*v if u+v<=1 else t*(u+v-1)+r*(1-v)+s*(1-u)
                need(abs(h-92)<1e-10,"unexpected interpolated sampled or diagonal vertex")
            corners_clipped+=len(clipped)
        return allpoints,cell_ids,corners_clipped,minstream

def guards(s,d,shared,m,school_parser):
    v=d["fleet"]
    kinds={a:nums(b) for a,b in re.findall(r'"(\w+)":\{"model":"[^"]+"[^\n]*?"half":Vector2\(([^()]+)\)',v)}
    fleet={}
    for k,kind,pos,yaw in re.findall(r'"id":"(pool_[a-z_0-9]+)","kind":"(\w+)","site":"\w+","at":Vector2\(([^()]+)\),"yaw":('+NUM+r')',v):
        dx,dz=kinds[kind]; fleet[k]=m.obb((-dx,-dz),(dx,dz),nums(pos),float(yaw))
    need(len(kinds)==6 and len(fleet)==17,"missing historic rotated BAYS")
    p=s["game/product_world.gd"]; v=s["game/village_layout.gd"]
    quote(p,'vehicle.position = Vector3(12,game._shore_height(12,12.5)+0.65,12.5)','vehicle.rotation.y = -PI*0.5',
         '"id":"bogiston_pickup"','"at":Vector2(-235,840),"yaw":0.0')
    stockpark={"beach":((12.,12.5),-math.pi/2),"bogiston_pickup":((-235.,840.),0.)}
    for k,pos in re.findall(r'"id":"(family_0[13]_car)".*?"at":Vector2\(([^()]+)\), "yaw":-PI/2',v):
        stockpark[k]=(nums(pos),-math.pi/2)
    need(len(stockpark)==4,"original #90 four original spots")
    quote(s["game/vehicle.gd"],"_add_box(Vector3(0,-0.05,0),Vector3(1.88,0.25,4.58))",
          "_add_box(Vector3(side*0.94,0.70,0.31),Vector3(0.10,1.03,0.10))")
    quote(s["game/rural_pickup.gd"],"_add_box(Vector3(0,-.10,.32),Vector3(1.78,.22,5.50))",
          "_add_box(Vector3(0,.05,2.33),Vector3(1.88,.16,1.55))","_add_box(Vector3(side*.94,.35,2.33),Vector3(.11,.50,1.55))")
    quote(s["game/pass_wagon.gd"],"car._add_box(LOCKER_AT+Vector3(0,0,0.095),Vector3(1.51,0.39,1.61))","car._add_box(BAGGAGE_AT,BAGGAGE_SIZE)")
    stock_body={}
    for key,(center,yaw) in stockpark.items():
        # Static exact stock body's yaw applied to outer projection of source
        # body colliders, separately from the wider conservative 3.3 m reservation.
        lo,hi=((-0.995,-2.43),(.995,3.105)) if key=="bogiston_pickup" else ((-.99,-2.29),(.99,2.29))
        stock_body[key]=m.obb(lo,hi,center,yaw)
    need(all(max(map(abs,tuple(v-c for v,c in zip(m.bounds(poly),stockpark[key][0]*2))))<3.3
             for key,poly in stock_body.items()),"four exact body corners escape source reserve")
    school8=json.loads(d["school_contract"])["school_proposal"]
    civic=json.loads(d["school_receipt"])
    read=load(shared/"orom-lr097-civic-visual/inputs/school_near.glb",school8["art_sha256"])
    groups,_=school_parser.mesh(read)
    art=np.array([t for ts in groups.values() for t in ts])
    need(len(art)==4186,"Debland school real mesh count changed")
    ss=school8["root"]
    tr=lambda arr:np.asarray(arr).reshape(-1,3)[:,[2,1,0]]*np.array([1.,1.,-1.])+np.array(ss)
    fixed=[q for lo,hi in school8["fixed_box_min_max"] for q in corners(lo,hi)]
    need(len(fixed)==23*8 and school8["orientation_degrees"]==90.,"school exact proxy cardinal compound")
    combo=np.r_[tr(art),tr(fixed)]
    school={"school_near_and_fixed":rect4(combo[:,[0,2]]),
            "school_short_footstrip":rect4(tr(school8["physical_footstrip_local_xyz"])[:,[0,2]])}
    support=school8["unchanged_stock_gravel_link_world_xyz"]
    half=school8["walk_half_width"]; school["existing_ground_to_gravel_center"]=[support[0][0],support[0][2]-half,support[-1][0],support[-1][2]+half]
    need(all(np.allclose(v,civic["school_geometry"]["author_footprint_pieces_xz"][k],atol=2e-7,rtol=0) for k,v in school.items()),
         "independent real school art vs three separately pinned rectangles")
    c=civic["clinic_art_only"];need(c["clinic_mount"] is False and c["replacement_parcel"] is None,"unapproved civic placement")
    reference={}; sheep={}
    for k,b in re.findall(r"^const (PAD|GATE_APPROACH|HOME_FLANK)\s*:?=\s*Rect2\(([^()]+)\)",d["sheep"],re.M):
        x,z,w,h=nums(b);sheep[k]=[x,z,x+w,z+h]
    need(len(sheep)==3,"historic exact three sheep parts")
    p=find(d["stock_fauna"],r"^const REGION\s*:?=\s*Rect2\(([^()]+)\)")[1]
    x,z,w,h=nums(p); reference["stock_pasture"]=[x-2,z-2,x+w+2,z+h+2]
    ch=find(s["game/rural_layout.gd"],r'"id":"chashmasor".*?"homes":\[(.*?)\],\s*"community":Vector2\(([^()]+)\)')[1]
    hom={k:(nums(pos),owner) for k,pos,owner in re.findall(r'"id":"([^"]+)".*?"center":Vector2\(([^()]+)\),"household":"([^"]+)"',ch)}
    need(len(hom)==3,"exact stock three Debland home bindings")
    service=nums(find(s["game/rural_layout.gd"],r'"id":"chashmasor".*?"community":Vector2\(([^()]+)\),"service":"workshop"')[1])
    houses={k:x for k,(x,_) in hom.items()}; houses["workshop"]=service
    # Exact authored old yard fencing, plus an orthogonal 0.12 m geometry guard.
    quote(s["game/settlement.gd"],"Vector3(side*8.35,0,-11.7)","else 11.2","else 9.5",
      "Vector3(-7.0,0,tree_z)","Vector3(7.0,0,tree_z)")
    tree_disks={}
    for k,(x,z) in houses.items():
        t=1 if x>CENTER[0] else -1
        q=sorted((x+t*-11.7,x+t*11.2))
        reference[k]=[q[0]-.12,z-8.55,q[1]+.12,z+8.55]
        for dz in (-7.,7.): tree_disks[k+str(dz)]=((x+t*9.5,z+dz),4.8)
    for k,b in school.items():reference[k]=[b[0]-.12,b[1]-.12,b[2]+.12,b[3]+.12]
    for k,b in sheep.items():reference["historic_sheep_"+k]=[b[0]-1,b[1]-1,b[2]+1,b[3]+1]
    for k,at in stockpark.items(): reference["stock_"+k]=[at[0][0]-3.3,at[0][1]-3.3,at[0][0]+3.3,at[0][1]+3.3]
    v3=load(shared/TRAVEL3[0],TRAVEL3[1]).decode()
    for key in ("CHA_JOIN","CHA_SPUR","CHA_BOUNDS","CHA_HALF_WIDTH","SOFT_EDGE_M"):
        pattern=r"const "+key+r"\s*:?=\s*(\[[\s\S]*?\]|[^\n]+)"
        shape=lambda q:re.sub(r"\s+","",find(q,pattern)[1])
        need(shape(v3)==shape(d["travel"]),"v3 eastern reservation drift: "+key)
    quote(v3,"static var _armed := false")
    reference["optional_debland_travel"]=[275.,1525.,329.,1541.]
    probe=(xz(school8["area_probe_center_xyz"]),school8["area_probe_radius_m"])
    need(probe==((257.,1530.),12.),"civic voluntary probe shifted")
    # Source tree worst horizontal maximum using separate upper envelope, not live foliage.
    t=.34+10*.049
    reach=(math.hypot(.10+.45*t*t,.08+.30*t*t)+(.35+3*.19)*3*(1.15-.34*.45)+1.15+
           (.31+.075*2.2)*1.32+.008)*.9+(.065+.018)*1.7*math.hypot(1,.43)
    quote(s["game/nature.gd"],"0.34 + branch_index * 0.049","0.35 + fork * 0.19","else 1.32")
    quote(s["shaders/foliage.gdshader"],"(gust * 0.065 + ripple * 0.018) * wind_strength")
    need(reach<4.8,"reserved tree envelope does not cover stock source extrema")
    return fleet,stockpark,stock_body,school,sheep,hom,reference,tree_disks,probe,reach


def polygon(m,b):return m.rect(tuple(b[:2]),tuple(b[2:]))
def grow(b,r):return [b[0]-r,b[1]-r,b[2]+r,b[3]+r]


def main():
    p=argparse.ArgumentParser()
    p.add_argument("--candidate",type=Path,required=True);p.add_argument("--shared",type=Path,required=True)
    p.add_argument("--stock-git",type=Path,required=True)
    args=p.parse_args()
    c=args.candidate;r=args.shared
    need({str(f.relative_to(c)) for f in c.rglob("*") if f.is_file()}==set(EXPECTED),"candidate allowlist drift")
    out={k:load(c/k,v) for k,v in EXPECTED.items()}
    l=json.loads(out["handoff/input-lock.json"]); want=json.loads(out[EVID])
    need(l["stock_commit"]==STOCK and l["stock_tree"]==TREE and l["owner_ledger"]=="7b36ad06126304417e9453978838509971eb0a41","owner/stock pins")
    world_=stock_input(args.stock_git,l)
    raw={k:load(r/fs,hs,kind).decode() for k,(fs,kind,hs) in l["reference_cuts"].items()}
    meshes={};geo=json.loads(out[GEOM]); layout=json.loads(out[DATA])
    need(layout["never_mount"] is True and layout["replace_no_site_or_household"] is True and layout["no_npc_schedule_or_lan"] is True,"not geometry-only layout")
    h=module(r,BED,"debland_peer_bed");ch=module(r,RAMP,"debland_peer_ramp")
    school=module(r,SCHOOL,"debland_peer_school")
    m=module(r,MATH,"spatial_math")
    reserves=guards(world_,raw,r,m,school)
    fleet,stockpark,stock_body,schoolpieces,sheep,stockhomes,protect,trees,probe,canopy=reserves
    pts=Plate(world_)
    houses=r/"orom-lr093-asset-mobile/houses"
    th=r/"orom-lr093-house-threshold/houses-threshold-v1"
    ref=json.loads(load(th/"threshold-contract.json",l["matched_threshold_contract_sha256"]))
    inv=json.loads(load(houses/"inventory.json",l["template_inventory_git_blob"],"git"))
    if isinstance(inv["compounds"],dict): inv=inv["compounds"]["havlii_bogh"]
    else: inv=next(v for v in inv["compounds"] if v["id"]=="havlii_bogh")
    approved=ref["compound_assets"]["havlii_bogh"]
    for k,v in geo["resources"]["havlii_bogh"].items():
        key={"near":"corrected_near","far":"matching_unchanged_far","ramp":"optional_static_ramps"}[k]
        need(v["sha256"]==approved[key]["sha256"],"detached original template asset swapped")
        meshes[k],_=h.parse_triangles(load((houses if v["source"]=="houses" else th)/v["leaf"],v["sha256"]))
    need({k:len(v.t) for k,v in meshes.items()}=={"near":2014,"far":594,"ramp":32},"raw triangle tally")
    old,_=h.parse_triangles(load(houses/"havlii_bogh_near.glb",l["known_wrong_original_near_sha256"]))
    roster={k["id"]:k for k in json.loads(raw["roster"])["households"] if k["site_id"]=="chashmasor"}
    props={k["household_id"]:k for k in json.loads(raw["property"])["households"] if k["site_id"]=="chashmasor"}
    need(len(roster)==13 and sum(x["home_binding"]["state"]=="awaiting_placement" for x in roster.values())==10,"actual ten separate pending households")
    need(all(roster[who]["home_binding"]=={"state":"existing_home","home_id":hid} for hid,(_,who) in stockhomes.items()),"protected existing three households")
    positive={}; paths={}; clouds={2:set(),4:set(),8:set()}; seen=set(); beds=set(); proofcount=0
    quote(world_["game/world_save.gd"],"game.player.global_position=value.player.position+Vector3.UP*.06")
    quote(world_["game/player.gd"],"_standing_height := 1.74","capsule.radius = 0.29")
    quote(world_["game/rural_world.gd"],"definition.center).abs().x<50","absf(at.z-definition.center.y)<53")
    for row in layout["plots"]:
        k=row["home_id"]; hhid=row["household_id"]; key=row["plot_key"]; assigned=[b["resident_id"] for b in row["beds"]]
        need(roster[hhid]["home_binding"]=={"state":"awaiting_placement","plot_key":key} and
             props[hhid]["home"]=={"state":"awaiting_placement","planned_plot_key":key} and props[hhid]["land"]["parcel_ids"]==[]
             and assigned==row["members"]==[m0["id"] for m0 in roster[hhid]["members"]] and len(assigned)==3 and not (set(assigned)&seen),"false role/land/bed attribution")
        need(all(w["life_stage"]!="elder" or b["top"]>=.44 for w,b in zip(roster[hhid]["members"],row["beds"])),"elder bed unsupported")
        need(not (beds & {v["bed_id"] for v in row["beds"]}),"bed IDs collide")
        beds.update(v["bed_id"] for v in row["beds"]);seen.update(assigned)
        kit=geo["plots"][k]; scope,path,bproof=sweep_math(h,ch,row,kit,meshes,old,inv)
        paths[k]=path
        rec=want["plots"][k]
        need(set(scope)==set(rec["ground"]["scope_components_xz"]) and all(np.allclose(b,np.array(rec["ground"]["scope_components_xz"][j]).ravel(),
                 atol=2.1e-6,rtol=0) for j,b in scope.items()),"actual art/route source footprint differs from reviewed box")
        mins={}
        source_flat={}
        for step in (2,4,8):
            uq=set(); cx=set(); cl=0; ds=math.inf
            for j,b in scope.items():
                v,cells,n,water=pts.grids(b,step);uq.update(v);cx.update(cells);cl+=n;ds=min(ds,water)
                prev=rec["ground"]["measured_ground_tiers_by_component"][j][str(step)]
                need(len(v)==prev["corner_samples"] and prev["m_from_92_range"]==[0.,0.] and n==prev["triangulated_envelope_candidates"],
                     "tier lattice/diagonal witness drift")
            clouds[step]|=uq
            source_flat[str(step)]={"unique_physical_or_visual_vertices":len(uq),"clipped_plane_witnesses":cl,"cells":sorted(cx),"min_stream_center_m":round8(ds)}
            proofcount+=cl
        polys=[polygon(m,b) for b in scope.values()]
        for tag,park in fleet.items():
            raw_dist=min(m.polygon_distance(b,park) for b in polys)
            inflated=min(m.polygon_distance(b,polygon(m,m.bounds(park,1))) for b in polys)
            need(raw_dist>1.065 and inflated>.065,"real rotated #38 bay or +1 m guard intersect")
            mins[tag]=(round8(raw_dist),round8(inflated))
        stock_body_dist={tag:round8(min(m.polygon_distance(b,poly) for b in polys)) for tag,poly in stock_body.items()}
        need(min(stock_body_dist.values())>3.30,"exact four rotated stock body bounds cross proposal")
        fixed_clear=min(m.polygon_distance(b,polygon(m,o)) for b in polys for o in protect.values())
        need(fixed_clear>.065,"stock old house/vehicle/school/sheep/travel guarded geometry conflict")
        school_clear=min(m.polygon_distance(b,polygon(m,protect[t])) for b in polys for t in schoolpieces)
        readiness=min(m.polygon_capsule(b,probe[0],probe[0])-probe[1] for b in polys)
        tree_dist=min(m.polygon_capsule(b,p,p)-rad for b in polys for p,rad in trees.values())
        need(readiness>.06 and tree_dist>.06,"source readiness/tree preserved strip no longer separate")
        e=[tuple(q) for q in path]
        lanes=[]
        for i,(a,b) in enumerate(zip(e,e[1:])):
            ln=math.dist(a,b); n=math.ceil(ln/.03)
            sample=[(a[0]+(b[0]-a[0])*j/n,a[1]+(b[1]-a[1])*j/n) for j in range(n+1)]
            # Exact road tolerance from bounded source; the last leg intentionally touches old gravel.
            clear=min(min(d-w for d,y,w,k in pts.roads(x)) for x in sample)-ln/(2*n)
            need(clear>(-.05 if i==len(e)-2 else .52),"normal dogleg intrudes old road before explicit handoff")
            for q in (a,b):
                need(max(abs(q[0]-280),0)<50 and abs(q[1]-1530)<53,"outdoor arm not inside stock decor-off rectangle")
            lanes.append(round8(clear))
        pose=rec["modeled_stock_existing_save_pose_counterexample"]
        x,y,z=pose["candidate_stock_ground_pose_xyz_m"]
        near_restore=[x,z,x,z]
        cr=m.rect((x-.29,z-.29),(x+.29,z+.29))
        need(min(m.polygon_distance(cr,polygon(m,q)) for q in protect.values())>.03 and
             min(m.polygon_distance(cr,q) for q in fleet.values())>1.03 and
             min(m.polygon_capsule(cr,p,p)-rad for p,rad in trees.values())>.03,"old-legal synthetic ground pose conflicts already with named legacy feature")
        g=pts.grids(near_restore,2);need(g and y==92.,"old ground counterexample not stock flat")
        sane=(row["center_m"][2]-z,y+.06-row["center_m"][1],x-row["center_m"][0])
        actual=[q for q in kit["fixed_boxes"] if q["kind"]=="wall" and q["minimum"][0]<sane[0]<q["maximum"][0]
                and q["minimum"][2]<sane[2]<q["maximum"][2] and q["minimum"][1]<sane[1]+.29 and q["maximum"][1]>sane[1]+.29]
        need(actual and [actual[0]["minimum"],actual[0]["maximum"]]==pose["wall_surface_local_xyz_min_max"]
            and pose["stock_restored_y_m"]==92.06 and pose["read_user_save"] is False,"old stock +60 mm not really obstructed by proposed wall")
        bproof.update({"meter_tiers":source_flat,"stock_named_guards_m":round8(fixed_clear),"closest_school_grown_guard_m":round8(school_clear),
           "civic_voluntary_probe_gap_m":round8(readiness),"old_tree_guard_gap_m":round8(tree_dist),"all_17_bays_raw_and_plus_1m_guard":mins,"actual_four_stock_body_rotated_projections_m":stock_body_dist,
           "outdoor_road_lower_bounds_m":lanes,"synthetic_unread_old_pose_and_restore":[[x,y,z],[x,92.06,z]]})
        positive[k]=bproof
    need(len(seen)==len(beds)==6 and len(positive)==2,"only six separate real proposed beds/members")
    n=paths["cha_home_p034"]; oldshortcut=[n[0],(263.75,n[0][1])]
    oldfake=m.polygon_capsule(polygon(m,schoolpieces["school_near_and_fixed"]),*oldshortcut)-.425
    need(oldfake<-.4,"substituted shortcut did not hit actual independently reconstructed school envelope")
    true=positive["cha_home_p034"]
    need(abs(true["closest_school_grown_guard_m"]-.13107964)<2e-6,"exact dogleg correct-school residual drift")
    short={"pool_chashma_01":((291.,1480.),(291.,1492.)),"pool_chashma_02":((250.,1524.),(264.,1524.)),
           "pool_chashma_03":((299.,1569.7),(287.,1569.7))}
    false_bays={k:round8(m.polygon_capsule(fleet[k],*v)-.425) for k,v in short.items()}
    need(all(v<0 for v in false_bays.values()),"historic continuous body capsule not physically in actual rotated bay")
    sheep_old=polygon(m,(299.,1528.,302.,1532.))
    need(m.clip_area(sheep_old,polygon(m,sheep["GATE_APPROACH"]))>3.,"historic sheep return missed")
    before=[(p,pts.counter_height(p)) for p in ((300.,1576.),(310.,1576.),(320.,1576.),(320.,1584.))]
    need(max(abs(v-92.) for _,v in before)>.12,"real sloped alternative not rejected by independent terrain formula")
    need(all(q["ground"]["native_crossing_traffic_claim"] is False and not q["ground"]["ground_collision_objects_allocated"] for q in want["plots"].values()),"author evidence inflates native or collision state")
    received={"schema":"orom.lr106.debland-independent-geometry-review/1","classification":"ACCEPT_DRY_GEOMETRY_ONLY_NATIVE_CONTINUE_HELD",
      "author_evidence_sha256":EXPECTED[EVID],"author_geometry_sha256":EXPECTED[GEOM],"owner_cut":l["owner_ledger"],"public_stock_commit":STOCK,
      "public_stock_tree":TREE,"stock_pathwise_raw_objects":len(world_),"historical_parked_bays_exact17":len(fleet),
      "stock_four_parked_positions":stockpark,"matched_prior_owned_house_links":len(stockhomes),"roster_only_proposed_beds":len(beds),
      "historical_sheep_actual_subrectangles":sheep,"school_4186_GLBTri_and_23_real_proxy_three_separate_footprints":schoolpieces,
      "p034_shortcut_signed_school_overlap_m":round8(oldfake),"three_historic_shortcut_capsules_exact_rotated_bay_signed_gaps_m":false_bays,
      "optional_road_v3_eastern_reserve_same_as_v2":True,"stock_tree_conservative_reach_m":round8(canopy),"terrain_false_grid_sample_m":before,
      "distinct_vertices_across_both_placements_by_tier":{str(k):len(v) for k,v in clouds.items()},
      "triangulated_envelope_height_checks":proofcount,"plots":positive,
      "physical_actor_or_engine_started":False,"actual_user_or_private_profile_read":False,"active_House_or_Save_requested":False}
    print(json.dumps(received,sort_keys=True,ensure_ascii=False,separators=(",",":")))

if __name__=="__main__":main()
