"""Independent fictional Суман clinic geometry, source tiers and conflicting-cut audit."""
import argparse,hashlib,itertools,json,math,os,re,struct,subprocess,sys,types
from pathlib import Path
import numpy as np

FILES={
 "README.md":"d9efd70a0f1bf4fb21e2d8cac126b2b03b4893985b52d3166c1b59d595cfa5ee",
 "alternate-clinic-site.json":"116f9055c12b69a799319b5db90ff5c5a9e1d346cfba293ab76bc4407893da2d",
 "clinic-alternate-source-proof.json":"bc0c8f4bedf1f2531ff9e26de9b7a63ef520580b6ba0b3f967ea1f5b1a3afe69",
 "freeze-manifest.json":"3baf5ece915806eac17187e48e44a81a96d7972ecb6895221e154dbba4ec1446",
 "verify_clinic_alternate.py":"263b2b323b2517aa8df1b5fb26ecd1c51167fa05ec1d9bf809a12274a24d03e0"}
STOCK="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
CUT="7b36ad06126304417e9453978838509971eb0a41"
G={
 "rural_layout":"9365c7a890a4db64a0b497e1300f4cdf64c15c48","world_stream":"0ec8e897c6fb3c7a369306ac3473b4e7e3e6530c",
 "rural_world":"6dc6f21990b3c9e2a0fe49745487c31dc82390ba","settlement":"003078c16e148d8c7c7b2734e6f79cf93f2d4276",
 "village_layout":"51d23fb132b98c6f70a0fb399bcb321d4ed03a45","world_save":"18066e9479863defd7d6a8700a25ba9ec8f45153",
 "player":"2d4d9fcf1b2c8595a1089927ac04b037b624cadd","product_world":"49a3e0b3a8fb4f23fc14817459cea8d159ff931c",
 "vehicle":"96a752486d3a60a50f44a5af59143af98a7de474","rural_pickup":"254bcdc6abe9c38d8010f5b68c7bf8f050178aca",
 "pass_wagon":"55971268af2ceeab40c6d116965ea4bb2de60849","rural_bridge":"7acfd7b177413cae9a6c99e7fff92c9667d99560"}
PATHS={
 "clinic":"orom-lr097-clinic/clinic-porch-v2/clinic-proxies-v2.json",
 "near":"orom-lr097-civic-visual/inputs/suman_near.glb",
 "far":"orom-lr097-civic-visual/inputs/suman_far.glb",
 "old_clinic":"orom-lr106-civic-services/civic-sites-v1/game/lr106_civic/sites.json",
 "school":"orom-lr106-civic-services/civic-sites-v2/civic-v2-source-proof.json",
 "new_chekal":"orom-lr106-housing-chekal/chekal-v1/handoff/evidence.json",
 "new_yoqand":"orom-lr106-housing/housing-v3/handoff/evidence.json",
 "new_debland":"orom-lr106-housing-debland/debland-v1/handoff/evidence.json",
 "goat":"orom-lr106-livestock-v2/site-source-receipt.json",
 "goat_hold":"orom-lr106-livestock-v2.1/site-handoff.NON_RUNNABLE.json",
 "road2":"orom-lr106-travel-spine-v2/game/lr106_travel/travel_spine.gd",
 "road3":"orom-lr106-travel-spine-v3/game/lr106_travel/travel_spine.gd",
 "road3_proof":"orom-lr106-travel-spine-v3/crosscut-admission.NON_RUNNABLE.json",
 "old_p021_p022":"orom-lr106-housing-chekal/inputs/rural_home_plots.gd",
 "old_p023":"orom-lr106-housing-chekal/inputs/bogiston_p023_home.gd",
 "old_fleet":"orom-lr106-fleet/reference/38-catalog.gd",
 "old_fleet_stream":"orom-lr106-fleet/reference/38-stream.gd",
 "old_sheep":"orom-lr106-livestock-v2/reference/pr87/lr060_chashmasor_sheep_yard.gd",
 "old_property":"orom-lr106-fleet/reference/70-property.json",
 "old_roster":"orom-lr106-housing-chekal/inputs/roster.v1.json"}
PINS={
 "clinic":"29f45094321b2904c72d845056cba45edc63330e1f3d996c7cd2c7b870984fa3",
 "near":"95d69f9bb6878f48302cffa07f92447814d78e5c4aea8e2f3d463e02433f4732",
 "far":"d953a4da3cdc0dfc36dd0dfb60f99db21bfa165b397edbbca5b64833844f0a58",
 "old_clinic":"cb9876979857d035fa19fb19d85509e69da65ede615aa81d2afd13a90615e060",
 "school":"4fdf4ccec5a8fcfc4c74249968babca01bbbb8a83c481a278eb276514847b3a8",
 "new_chekal":"7a1f408fb61eff02d8c4832092fd479de9e38d365149b6fed44309c74108449f",
 "new_yoqand":"8d66adc6f48b8ad72eee5cb32fde800f7544b05e8f2f3b671164c686f255f87e",
 "new_debland":"abb7cad1f376ce5bbf9d4f4db43e4f8bbb501e2972a5778cf12c6e2495489dc0",
 "goat":"6392fc84105ec7969f41f724a9534ca8b92a22b8633c01c11fc709c7d4555988",
 "goat_hold":"271f799df7d3669dbd908fdf8aca4b78f60c6efa12f834e1ccd2a69c06fbc292",
 "road2":"e0bef3d166534d3a65f11a1009449655ff955e4ae012b5ba356f061acdfa1fb0",
 "road3":"fcee7616a1f1bad7f27f58edede6dfdb2a176aff4d3d0a0f56a273a01f144b2f",
 "road3_proof":"2ce00cd45f8483e99d902dac60d5f50ad3167e2384d11b7a6ca004f5937cbb85",
 "old_p021_p022":"870bc3b11228538cc36c0acf0bd657d8b723c0ba",
 "old_p023":"39d5387244ea1eea582305d71ae207cd79af45bb","old_fleet":"3728f7ad4330c603f0dfefb4497640f259129c40",
 "old_fleet_stream":"f6cb64d27a990cd096354ce68dd9e504c1d22154","old_sheep":"f502a16e055885ea2421e2f134872d9484dd6be2",
 "old_property":"4ea0a7066200d7a6177a68bae5452ff4f38e3ebe","old_roster":"7927b94e5f5e3a55b0f99c9aedcdb1e4e128b0c0"}
NUM=r"[-+]?(?:\d+(?:\.\d*)?|\.\d+)"
X0=-208.
CENTER=np.asarray((-208.,34.025,800.))


def need(x,msg):
    if not x:raise ValueError(msg)


def sha(b):return hashlib.sha256(b).hexdigest()
def blob(b):return hashlib.sha1(b"blob "+str(len(b)).encode()+b"\0"+b).hexdigest()
def decimals(x):return round(float(x),8)
def vals(x):return tuple(map(float,re.findall(NUM,x)))
def vectors(x,n=3):return [vals(s) for s in re.findall(r"Vector"+str(n)+r"\(([^()]*)\)",x)]
def rect(xs):
    a=np.asarray(list(xs)).reshape(-1,2);return tuple(map(float,a.min(0)))+tuple(map(float,a.max(0)))
def grow(b,r):return (b[0]-r,b[1]-r,b[2]+r,b[3]+r)
def gap(a,b):return math.hypot(max(a[0]-b[2],b[0]-a[2],0.),max(a[1]-b[3],b[1]-a[3],0.))


def exact(path,d):
    path=path.absolute()
    need(path.resolve()==path and path.is_file() and path.stat().st_size<20_000_000,"not bounded frozen source "+str(path))
    b=path.read_bytes()
    need((blob(b) if len(d)==40 else sha(b))==d,"source pin mismatch "+str(path))
    return b


def module(r,p,d,name):
    q=r/p;b=exact(q,d)
    m=types.ModuleType(name);m.__file__=str(q);sys.modules[name]=m
    exec(compile(b,str(q),"exec"),m.__dict__,m.__dict__)
    return m


def git(db,*arg):
    env={"PATH":"/usr/bin:/bin","LANG":"C","GIT_CONFIG_NOSYSTEM":"1","GIT_CONFIG_GLOBAL":"/dev/null",
       "GIT_NO_LAZY_FETCH":"1","GIT_NO_REPLACE_OBJECTS":"1","GIT_OPTIONAL_LOCKS":"0","GIT_TERMINAL_PROMPT":"0",
       "GIT_CONFIG_COUNT":"1","GIT_CONFIG_KEY_0":"protocol.allow","GIT_CONFIG_VALUE_0":"never"}
    return subprocess.check_output(["/usr/bin/git","--git-dir="+str(db),*arg],env=env,timeout=10)


def rx(s,p):
    m=re.search(p,s,re.M|re.S);need(m is not None,"missing source seam "+p[:88]);return m


def quote(s,*p):
    for q in p:need(q in s,"source seam missing "+q)


def stock(db):
    b=git(db,"cat-file","commit",STOCK)
    need(b.splitlines()[0]==b"tree "+TREE.encode() and hashlib.sha1(b"commit "+str(len(b)).encode()+b"\0"+b).hexdigest()==STOCK,"public stock tree mismatch")
    out={}
    for k,pin in G.items():
        p=STOCK+":game/"+k+".gd";b=git(db,"cat-file","blob",p)
        need(blob(b)==pin and git(db,"rev-parse",p).decode().strip()==pin,"wrong stock file "+k)
        out[k]=b.decode()
    return out


class Terrain:
    def __init__(self,s):
        g=s["rural_layout"];w=s["world_stream"]
        quote(g,"1.0-smoothstep(48.0,76.0,maxf(absf(d.x),absf(d.y)))","absf(ground-stream.y)*2.4+9.0,15.0,85.0",
           "var orchard:=1.0-smoothstep(49.0,82.0","var shoulder_width:=clampf(absf(ground-road.y)*2.8+11.0,15.0,95.0)",
           "if z<=RIDGE_ENTRY_Z:return value","const BRIDGE_CENTER := Vector3(-147.7,41.9826086956522,999.791304347826)")
        quote(w,"const PHYSICS_RADIUS:=80.0","const GRID_STEPS:=[2.0,4.0,8.0,32.0]","var lod:=0 if physical",
          "const CELL_SIZE:=64.0","values[index]=heights[index]/step",
          "if regular:top=PackedInt32Array([a,a+1,a+xs.size(),a+1,a+xs.size()+1,a+xs.size()])")
        self.rivers=vectors(rx(g,r"^const STREAM := \[(.*?)\nconst")[1])
        self.roads=[(key,float(w),vectors(pt)) for key,w,pt in re.findall(r'"id":"([^"]+)".*?"width":('+NUM+r'),"points":\[(.*?)\]\}',
          rx(g,r"^const BASE_ROADS := \[(.*?)\n\]")[1],re.S)]
        need(len(self.rivers)==20 and len(self.roads)==4,"main stock road/stream table incomplete")
    @staticmethod
    def dist(p,a,b):
        d=(b[0]-a[0],b[2]-a[2]);u=(p[0]-a[0],p[1]-a[2]);t=max(0.,min(1.,sum(x*y for x,y in zip(d,u))/sum(x*x for x in d)))
        return math.hypot(u[0]-d[0]*t,u[1]-d[1]*t),a[1]+(b[1]-a[1])*t
    def rdist(self,p):
        return min(self.dist(p,a,b) for a,b in zip(self.rivers,self.rivers[1:]))
    def road(self,p):
        rows=[]
        for k,w,v in self.roads:
            for a,b in zip(v,v[1:]):rows.append((*self.dist(p,a,b),w,k))
        for (x,z),y,n in [((-250.,800.),34.,"chikal_loop"),((280.,1530.),92.,"debland_loop")]:
            rows.append((abs(math.hypot(p[0]-x,max(abs(p[1]-z)-26.,0.))-12.),y,3.,n))
        return min(rows,key=lambda a:a[0])
    @staticmethod
    def smooth(a,b,c):
        t=min(1.,max(0.,(c-a)/(b-a)));return t*t*(3.-2.*t)
    def y(self,x,z):
        need(-250<=x<=-198 and 790<=z<=816,"beyond independently reduced east terrace source domain")
        s=self.smooth
        v=7.+(z-180.)*.05
        valley=math.sin(.0037*z)*95.-70
        v+=min(1.4,abs(x-valley)/680.)**2*(38.+z*.055)
        v+=math.sin(.009*x+.005*z)*7+math.cos(.018*x-.011*z)*3.6+math.sin(.041*x+.019*z)*.75
        t=s(48.,76.,max(abs(x+250),abs(z-800)))
        v=t*v+(1.-t)*34.
        need(math.hypot(x+380,z-718)>82. and max(abs(x-280),abs(z-1530))>76. and math.hypot(x+147.7,z-999.7913)>40.,"unbounded secondary plateau/orchard/bridge")
        rd,wy=self.rdist((x,z))
        bw=max(15.,min(85.,abs(v-wy)*2.4+9.))
        wet=1.-s(1.7,bw,rd)
        v=v+(wy-.30-v)*wet
        need(rd>4.5,"uncontrolled incised stream influence; no dry claim")
        d,yy,w,_=self.road((x,z))
        a=s(w,w+max(15.,min(95.,abs(v-yy)*2.8+11.)),d)
        return v*a+yy*(1.-a)
    def ym(self,x,z,step):
        # Match actual float32 physics heightmap vs direct visual Vertex3 data.
        v=self.y(x,z)
        q=step if step==2 else 1.
        return struct.unpack("<f",struct.pack("<f",v/q))[0]*q
    def piece(self,p,step,diag):
        x,z=p;i=-768+math.floor((x+768)/step)*step;j=-24+math.floor((z+24)/step)*step
        u,v=(x-i)/step,(z-j)/step
        a,b,c,d=(self.ym(xx,zz,step) for xx,zz in ((i,j),(i+step,j),(i,j+step),(i+step,j+step)))
        if diag=="stock_regular":
            return a+u*(b-a)+v*(c-a) if u+v<=1 else d+(1-u)*(c-d)+(1-v)*(b-d)
        return a+u*(b-a)+v*(d-b) if u>=v else a+v*(c-a)+u*(d-c)
    def grids(self,bounds,step):
        out=set()
        for x,z,xx,zz in bounds:
            for i in range(math.floor((x+768)/step),math.ceil((xx+768)/step)+1):
                for j in range(math.floor((z+24)/step),math.ceil((zz+24)/step)+1):
                    out.add((-768+step*i,-24+step*j))
        got=[self.ym(x,z,step) for x,z in out]
        return {"vertices":len(out),"grade_min_max_m":[decimals(min(got)),decimals(max(got))]}

def asset_geometry(plan,z,c,binlib):
    need(plan["world_root_xyz_m"]==[-208.,34.025,800.] and plan["yaw_deg"]==0 and plan["outside_direction"]=="+Z",
         "independent clinic host geometry or orientation changed")
    need(plan["glb_sha256"]=={"near":PINS["near"],"far":PINS["far"]} and plan["fixed_asset_contract_sha256"]==PINS["clinic"],
         "asset pairing no longer exact")
    p=c["proxies"]
    need(len(p)==21 and c["walkable"]==plan["asset_walkable_floor_shapes_scoped_local"] and
         c["walkable"]["ramp_top"]==[[-1.08,.22,5.4],[1.08,.22,5.4],[1.08,0.,8.7],[-1.08,0.,8.7]],"missing real floor, roof or ramp support")
    light=(0,1.29,-1.16);feet=(0,.22,-.85)
    f=np.array(light);good=[]
    path=[(r[0],r[2]) for r in plan["asset_validated_center_route_local_xyz_m"]]
    need(path[0]==path[-1]==(0.,8.39) and plan["doorway_xyz_m"]==[-208.,34.245,803.11],"exact current centered threshold route")
    path=[(0.,8.7),*path,(0.,8.7)]
    def ray_shape(start,end,triangles):
        # Independently vectorized Möller-Trumbore over all real source triangles.
        e1=triangles[:,1]-triangles[:,0];e2=triangles[:,2]-triangles[:,0]
        delta=end-start
        pv=np.cross(delta,e2); det=np.einsum("ij,ij->i",e1,pv)
        ids=np.flatnonzero(np.abs(det)>1e-10)
        inv=1./det[ids]; t=start-triangles[ids,0]; u=np.einsum("ij,ij->i",t,pv[ids])*inv
        q=np.cross(t,e1[ids]);v=(q@delta)*inv
        d=np.einsum("ij,ij->i",e2[ids],q)*inv
        return bool(np.any((u>=-1e-9)&(v>=-1e-9)&(u+v<=1.+1e-9)&(d>1e-7)&(d<1.-1e-7)))
    hints={}
    for role,n in (("near",5880),("far",1336)):
        mesh,atlas=binlib.unpack_mesh(z[role]); need(len(mesh)==n,"actual accepted binary triangle count mismatch")
        npmesh=np.asarray(mesh)
        good.append(npmesh.reshape(-1,3))
        support=binlib.supports(mesh)
        shell=[(i,t) for i,t in enumerate(mesh) if i not in support]
        extra=min(binlib.direct_clearance(a,b,shell) for a,b in zip(path,path[1:]))[0]
        rim=binlib.direct_clearance((.70,8.68),(.70,5.42),shell)[0]
        heights=[binlib.ray_floor((0.,3.11),t) for t in mesh]
        head=min(h-.22-1.74 for h in heights if h is not None and h>.22+1.74)
        # Primary focus at standing eye/chest, not imagined patient or staff dialogue.
        eyes=[np.array((feet[0],feet[1]+eye,feet[2])) for eye in (1.56,1.12)]
        clear=all(not ray_shape(o,f,npmesh) for o in eyes)
        need(clear and extra>.26498 and head>.529 and rim<0.,"real geometry fails doorway or rail negative")
        across=0
        for rr in np.linspace(-.9,.9,13):
            h=[binlib.ray_floor((rr,8.699),mesh[i]) for i in support]
            need(any(y is not None and abs(y-.001/15)<1e-5 for y in h),"asset toe strip not actually supported")
            across+=1
        hints[role]={"triangles_read":n,"actual_atlas_sha256":atlas,"extra_clearance_m":decimals(extra),
          "door_extra_headroom_m":decimals(head),"offcenter_actual_rail_signed_gap_m":decimals(rim),
          "standing_eye_and_chest_unobstructed":clear,"raw_supported_toe_points":across}
    need(np.allclose(good[0].min(0),good[1].min(0),atol=2e-8,rtol=0) and
        np.allclose(good[0].max(0),good[1].max(0),atol=2e-8,rtol=0),"actual shell tier inconsistent")
    allx=np.concatenate(good)+CENTER
    b=rect(allx[:,[0,2]])
    need(np.allclose(b,plan["conservative_full_art_and_static_world_bounds_xz"],atol=2e-8,rtol=0),"actual shell extent disagreement")
    extra=min(binlib.direct_clearance(a,b,[],p) for a,b in zip(path,path[1:]))[0]
    need(extra>.26498,"fixed post/arch/rail shape obstructs route")
    return b,hints,decimals(extra)


def trail_math(plan,m):
    nodes=[tuple(q) for q in plan["outside_center_nodes_world_xz"]]
    triangles=np.asarray(plan["proposed_taper_triangle_data_world_xyz"])
    need(len(nodes)==39 and triangles.shape==(46,3,3),"actual station or built-area recipe shape changed")
    need(nodes[:3]==[(-208.,808.68),(-208.,808.7),(-208.,809.0)] and nodes[-3:]==[(-234.7,810.4),(-235.,810.4),(-238.,810.4)],
         "no measured stock throat/shoulder/terminal")
    normals=[];edges=[];outer=[]
    xc,zc=-209.4,809.
    y0=34.025
    graded=[]
    for j,(x,z) in enumerate(nodes):
        if j<3:
            nx,nz=-1.,0.
            q=max(0,z-808.70)
        elif z<810.4-1e-7:
            ox,oz=(x-xc)/1.4,(z-zc)/1.4
            need(abs(math.hypot(ox,oz)-1.)<1e-7,"turn not actual 1.40m circular center line")
            nx,nz=-ox,-oz
            q=.3+1.4*math.atan2(oz,ox)
        else:
            nx,nz=0.,-1.
            q=.3+1.4*math.pi/2+xc-x
        y=34.+.025*max(0.,1.-q/1.7)
        graded.append(q)
        normals.append((nx,nz))
        edges.append(((x+.9*nx,y,z+.9*nz),(x-.9*nx,y,z-.9*nz)))
    for (a,b),(c,d) in zip(edges,edges[1:]):outer.append(((a[0],a[2]),(b[0],b[2]),(d[0],d[2]),(c[0],c[2])))
    extent=[rect(p) for p in outer]
    need(np.allclose(extent,plan["outside_full_width_conservative_piece_boxes_world_xz"],rtol=0,atol=2.0e-8),
         "exact 1.8m swept multipart foot-strip footprint changes")
    expected=[]
    for j,((a,b),(c,d)) in enumerate(zip(edges,edges[1:])):
        if graded[j]>=1.7-5e-8:break
        expected.extend(((a,b,d),(a,d,c)))
    need(np.allclose(expected,triangles,rtol=0,atol=2.2e-8),"physical approved 1.70m taper triangles do not match continuous rounded stock path")
    cross=np.cross(triangles[:,1]-triangles[:,0],triangles[:,2]-triangles[:,0])
    need(float(np.max(cross[:,1]))<-1e-8,"taper top not clockwise in source")
    grade=float(np.max(np.linalg.norm(cross[:,[0,2]],axis=1)/(-cross[:,1])))
    need(.040<grade<.042 and abs(max(graded[:24])-1.70)<4e-8,"conservative taper not limited to 4.12% and 1.70m")
    ranks=[abs((nodes[i][0]-nodes[i-1][0])*(normals[i][1]-normals[i-1][1])-
               (nodes[i][1]-nodes[i-1][1])*(normals[i][0]-normals[i-1][0])) for i in range(1,len(nodes))]
    nominal=.3+1.4*math.pi/2+28.6
    need(abs(nominal-plan["one_way_ramp_to_loop_center_length_m"])<1e-6,"actual slope toe to stock center length drift")
    # Measured inside chord offset is conservative compared with using nominal mouth width.
    turn_steps=[math.acos(min(1.,max(-1.,sum(a*b for a,b in zip(p,q))))) for p,q in zip(normals,normals[1:])]
    inner_width_min=1.8*math.cos(max(turn_steps)/2)
    need(inner_width_min>1.79 and inner_width_min-2*(.29+.08)>1.05,
         "continuous planted turn does not preserve living-capsule lateral allowance")
    return extent,nodes,{"outdoor_stations":len(nodes),"source_chain_length_m":decimals(nominal),
       "exact_nominal_turn_radius_m":1.4,"actual_closed_band_chord_width_lower_m":decimals(inner_width_min),
       "extra_body_clearance_across_band_m":decimals(inner_width_min-2*(.29+.08)),
       "taper_clockwise_triangle_count":len(triangles),"taper_max_grade_ratio":decimals(grade),
       "taper_y_min_max_m":[decimals(np.min(triangles[:,:,1])),decimals(np.max(triangles[:,:,1]))],
       "short_visible_strip_foundation_not_staff_claim":True}

def rect_codes(text,keys):
    d={}
    for k,q in re.findall(r"^const (\w+)\s*:?=\s*Rect2\(([^()]+)\)",text,re.M):
        if k in keys:
            x,z,w,v=vals(q);need(w>0 and v>0,"invalid reserved extents");d[k]=(x,z,x+w,z+v)
    need(set(d)==set(keys),"missing physical source rectangle "+str(keys));return d


def cover(s,z,rich,art,pieces,proof,m):
    rural=s["rural_layout"]
    section=rx(rural,r"^const VILLAGES := \[(.*?)\n\]")[1]
    home={}
    for h,pos,role in re.findall(r'"id":"((?:bog|cha)_home_0[123])".*?"center":Vector2\(([^()]+)\),"household":"([^"]+)"',section):
        home[h]=(vals(pos),role)
    village_layout=s["village_layout"]
    for h,p,role in re.findall(r'"id":"(home_0[123])".*?"center":Vector2\(([^()]+)\), "household":"([^"]+)"',village_layout):
        home[h]=(vals(p),role)
    need(len(home)==9,"old house identity set drift")
    services={k:vals(p) for p,k in re.findall(r'"community":Vector2\(([^()]+)\),"service":"([^"]+)"',section)}
    need(set(services)=={"bakery","workshop"},"stock rural community fixed source changed")
    st={k:growth for k,(p,_) in home.items() for x,z in (p,) for growth in ((x-13,z-9,x+13,z+9),)}
    for k,pos in services.items():
        x,z0=pos;st[k]=(x-13,z0-9,x+13,z0+9)
    pth=z["old_p021_p022"].decode()
    quote(pth,'const FLOOR:=.066','const BACK:=4.03','const PAVING_DEPTH:=-7.26',"Vector3(9.14,.24,BACK-PAVING_DEPTH+.05)")
    old={}
    pt={}
    for k,h,p in re.findall(r'"id":"(bog_infill_0[12])".*?"household":"([^"]+)".*?"center":Vector2\(([^()]+)\)',pth):
        x,z0=vals(p);sgn=-1 if x<-250 else 1
        a,b=sorted((x-10*sgn,x+5.1*sgn));old[k]=(a,z0-5.15,b,z0+5.15);pt[k]=h
    need(set(old)=={"bog_infill_01","bog_infill_02"} and pt["bog_infill_02"]=="household_p022","historic p021/p022 real floor source")
    p023=rect_codes(z["old_p023"].decode(),{"PAD","REAR_YARD","YARD_FOOTWAY","YARD_LINK"})
    old.update({"p023_"+k:v for k,v in p023.items()})
    quote(rich,"rural_home_plots.gd")
    # Do not claim any of the richer bindings are mounted in #90.
    roster={x["id"]:x for x in json.loads(z["old_roster"])["households"]}
    prop=json.loads(z["old_property"])["households"]
    need(all(roster[h]["home_binding"]=={"state":"existing_home","home_id":k} for k,(_,h) in home.items()) and
      all(roster[h]["home_binding"]=={"state":"existing_home","home_id":k} for k,h in pt.items()) and
      roster["household_p023"]["home_binding"]=={"state":"existing_home","home_id":"bog_infill_03"} and
      len([x for x in prop if x["home"].get("id")])==11,"historical family/property canonical shape link mismatch")
    other={}
    for tag in ("new_chekal","new_yoqand","new_debland"):
        apo=json.loads(z[tag])
        for key,row in apo["plots"].items():
            if tag=="new_chekal":
                box=row["geometry_and_stock_placement"]["full_scope_envelope_xz"]
                other[key]=rect(box)
            elif tag=="new_yoqand":
                other[key]=rect(row["footprint_with_approach_world_xz_m"])
            else:
                # Keep separate component polygons rather than assuming vacancy
                # inside a curved occupied approach or erasing a school seam.
                for k,p in row["ground"]["scope_components_xz"].items():other[key+"_"+k]=rect(p)
    school=json.loads(z["school"])
    need(school["clinic_art_only"]["replacement_parcel"] is None and school["native_placement"] is False,"original withdrawn clinic/held school ambiguity")
    other.update({"school_"+k:tuple(p) for k,p in school["school_geometry"]["author_footprint_pieces_xz"].items()})
    other.update({"sheep_"+k:p for k,p in rect_codes(z["old_sheep"].decode(),{"PAD","GATE_APPROACH","HOME_FLANK"}).items()})
    goat=json.loads(z["goat"]);gh=json.loads(z["goat_hold"])
    need(not gh["may_mount"] and gh["provisional_pen_xz"]==goat["transverse_parcel_xz"] and
         gh["provisional_path_xz"]==goat["hypothesis_only_service_care_route"],"v2.1 disciplined goat no-mount gate")
    other["goat_pen"]=tuple(goat["transverse_parcel_xz"])
    for i,(a,b) in enumerate(zip(goat["hypothesis_only_service_care_route"],goat["hypothesis_only_service_care_route"][1:])):
        other[f"goat_approach_{i}"]=grow(rect([a,b]),1.)
    r2=z["road2"].decode();r3=z["road3"].decode();held=json.loads(z["road3_proof"])
    need(held["placement_or_save_edits_permitted"] is False and held["native_witness_run"] is False and held["admit_v2_west_feeder_with_approved_p021"] is False,"native/source cut must stay separated")
    for name,ext in rect_codes(r2,{"BOG_BOUNDS","CHA_BOUNDS"}).items():other["road_v2_"+name]=ext
    current=vectors(rx(r3,r"^const BOG_SPUR := \[(.*?)\n\]")[1])
    current += vectors(rx(r3,r"^const BOG_JOIN := (Vector3\([^()]+\))")[1])
    need(len(current)==14 and current[-1]==(-250.,34.,789.6),"exact corrected v3 path source")
    for i,(a,b) in enumerate(zip(current,current[1:])):
        other["road_v3_west_"+str(i)]=grow(rect([(a[0],a[2]),(b[0],b[2])]),3.8)
    q=z["old_fleet"].decode();quote(z["old_fleet_stream"].decode(),"spec.half.x*2.0","spec.half.y*2.0","pose.basis")
    dims={k:vals(w) for k,w in re.findall(r'"(\w+)":\{"model":"[^"]+"[^\n]*?"half":Vector2\(([^()]+)\)',q)}
    fleet={}
    for k,role,p,y in re.findall(r'"id":"(pool_[a-z_0-9]+)","kind":"(\w+)","site":"\w+","at":Vector2\(([^()]+)\),"yaw":('+NUM+r')',q):
        u,v=dims[role];fleet[k]=m.obb((-u,-v),(u,v),vals(p),float(y))
    need(len(fleet)==17 and len(dims)==6,"old rotated reservations missing")
    stockcar={}
    for id,n in re.findall(r'"id":"(family_0[13]_car)".*?"at":Vector2\(([^()]+)\), "yaw":-PI/2',s["village_layout"]):
        stockcar[id]=(vals(n),-math.pi/2)
    quote(s["product_world"],'vehicle.position = Vector3(12,game._shore_height(12,12.5)+0.65,12.5)',
          'vehicle.rotation.y = -PI*0.5','"at":Vector2(-235,840),"yaw":0.0')
    stockcar.update({"beach":((12.,12.5),-math.pi/2),"bogiston_pickup":((-235.,840.),0.)})
    quote(s["rural_pickup"],"_add_box(Vector3(side*.94,.35,2.33),Vector3(.11,.50,1.55))")
    quote(s["vehicle"],"_add_box(Vector3(0,-0.05,0),Vector3(1.88,0.25,4.58))")
    quote(s["pass_wagon"],"car._add_box(BAGGAGE_AT,BAGGAGE_SIZE)")
    need(len(stockcar)==4,"exact four source-parked slots")
    park_body={}
    for n,(p,yaw) in stockcar.items():
        a,b=((-0.995,-2.43),(.995,3.105)) if n=="bogiston_pickup" else ((-.99,-2.29),(.99,2.29))
        park_body[n]=m.obb(a,b,p,yaw)
    composed=[art,*pieces]
    st.update(old);st.update(other)
    distances={k:decimals(min(gap(b,p) for b in composed)) for k,p in st.items()}
    fleet_guard={k:decimals(min(gap(p,m.bounds(poly,1.)) for p in composed)) for k,poly in fleet.items()}
    native_static_bounds={k:decimals(min(gap(p,m.bounds(poly)) for p in composed)) for k,poly in park_body.items()}
    stock_guard={k:decimals(min(gap(p,grow((q[0][0],q[0][1],q[0][0],q[0][1]),3.3)) for p in composed)) for k,q in stockcar.items()}
    need(min(distances.values())>1.96 and min(fleet_guard.values())>1.5 and min(native_static_bounds.values())>1.5,
         "actual compound or path intersects separately held source allocation")
    a=decimals(gap(art,old["bog_infill_02"])); b=decimals(min(gap(q,old["bog_infill_02"]) for q in pieces))
    need(abs(a-1.98)<2e-7 and abs(b-4.35)<2e-7 and abs(distances["bakery"]-3.7)<2e-7,"historical parcel clearances changed")
    # Confirm the historic counterexample directly with source slabs. Do not move old plot or reuse clinic orientation.
    retired=json.loads(z["old_clinic"])["placements"][0]
    need(retired["root"]==[-221,34.025,800] and retired["sector"]==-1,"withdrawn orientation cut")
    lo,hi=next(t for t in retired["fixed_box_min_max"] if t==[[-5.4,0,-3.2],[5.4,.22,3.2]])
    w=np.asarray(list(itertools.product(*zip(lo,hi))))[:,[2,1,0]]*np.array([-1,1,1])+np.asarray(retired["root"])
    p0=np.array((-228.285,33.826,795.43));p1=np.array((-216.945,34.066,804.57))
    overlap=float(np.prod(np.maximum(0,np.minimum(p1,w.max(0))-np.maximum(p0,w.min(0)))))
    need(abs(overlap-2.398336)<1e-9 and gap((-234.7,799.1,-208.,800.9),old["bog_infill_02"])==0,
         "older center or direct replacement axis should still be refused")
    # Actual stock garden trees: at village service root, -PI/2 vs +PI/2 per X side.
    quote(s["settlement"],"Vector3(-7.0,0,tree_z)","Vector3(7.0,0,tree_z)","else 9.5")
    tree_count=[]
    for name,(x,z0) in services.items():
        cx=-250. if name=="bakery" else 280.
        sign=1 if x>cx else -1
        for off in (-7,7):
            t=(x+9.5*sign,z0-off*sign)
            tree_count.append(min(gap(b,(t[0],t[1],t[0],t[1])) for b in composed)-4.8)
    need(min(tree_count)>.8,"stock real planted tree reserve intruded")
    return {"exact_preexisting_and_proposed_reservations":distances,"source_tree_envelope_extra_clearance_m":decimals(min(tree_count)),
      "full_17_historical_rotated_bay_plus_one_meter_guards":fleet_guard,"four_stock_rotated_source_body_aabb_gaps":native_static_bounds,
      "four_stock_original_envelopes_gaps":stock_guard,"old_p022_collider_overlap_m3":decimals(overlap),
      "current_shell_to_p022_m":a,"current_foot_link_to_p022_m":b,
      "stock_road_preexisting_crossing_is_still_shared_not_pedestrian_exclusivity":True}

def main():
    ap=argparse.ArgumentParser(allow_abbrev=False)
    ap.add_argument("--candidate",type=Path,required=True);ap.add_argument("--stock-git",type=Path,required=True)
    ap.add_argument("--shared",type=Path,required=True);ap.add_argument("--rich-world-dir",type=Path,required=True)
    a=ap.parse_args(); root=a.candidate;r=a.shared
    need({str(x.relative_to(root)) for x in root.rglob("*") if x.is_file()}==set(FILES),"exact five files only")
    data={k:exact(root/k,v) for k,v in FILES.items()}
    plan=json.loads(data["alternate-clinic-site.json"]);proof=json.loads(data["clinic-alternate-source-proof.json"])
    manifest=json.loads(data["freeze-manifest.json"])
    need(manifest["independent_peer_required"] is True and manifest["active_original_world_modified"] is False,
       "acceptance elevated beyond source")
    need(plan["owner_cut"]==CUT and plan["source_head"]==STOCK and plan["stock_tree"]==TREE and
      plan["only_site_source_candidate_no_property_claim"] is True and plan["historical_p022_unchanged"] is True and
      all(x is False for x in plan["limits"].values()) and proof["native_flags_all_held"] is True,"native/placement/clinical/service flag drift")
    s=stock(a.stock_git)
    rich=exact(a.rich_world_dir/"rural_world.gd","a42d70b3c2eb2835fe869e6146858c00fe07d175").decode()
    need(exact(a.rich_world_dir/"rural_layout.gd",G["rural_layout"]).decode()==s["rural_layout"],"rich/public terrain bytes unexpectedly drift")
    z={k:exact(r/p,PINS[k]) for k,p in PATHS.items()}
    c=json.loads(z["clinic"])
    binlib=module(r,"orom-lr097-clinic-peer/independent_clinic.py","3fad814969234d8dee574ddf2bcd6aee56ca628ae9d166e915ab073ee78d355a","clinic_alt_independent_binary")
    m=module(r,"orom-lr106-spatial-guard/spatial_math.py","b123ee06d07fe77ba1abd5d53dd9f673e695eb9ba237e426226223a6d6d35d1e","clinic_alt_geometry_math")
    art,assets,fixed=asset_geometry(plan,z,c,binlib)
    pieces,nodes,corridor=trail_math(plan,m)
    # Center crosses the established east leg only on the explicit final join,
    # not by granting either a road edit or a pedestrian priority.
    t=Terrain(s)
    physical={}
    for step in (2,4,8):physical[str(step)]=t.grids([art,*pieces],step)
    cells=set((math.floor((x+768)/64),math.floor((z+24)/64)) for b in [art,*pieces] for x,z in itertools.product(b[::2],b[1::2]))
    need(cells=={(8,12),(8,13)} and physical["2"]=={"vertices":97,"grade_min_max_m":[34.,34.]},
         "physical 2 m source corners or two-cell scope fail")
    for step in (2,4,8):
        row=proof["source_terrain"]["heightmap_vertex_tiers"][f"tier_{step}m"]
        need(row["vertices"]==physical[str(step)]["vertices"] and
          np.allclose((row["packed_min_m"],row["packed_max_m"]),physical[str(step)]["grade_min_max_m"],rtol=0,atol=3e-6),
          "physical/visual source tier drift off independent terrain formula")
    coarse={}
    for step in (2,4,8):
        regular=[];other=[]
        for zz in np.linspace(art[1],art[3],81):
            regular.append(t.piece((art[2],zz),step,"stock_regular"));other.append(t.piece((art[2],zz),step,"alternate_diagonal"))
        both=regular+other
        coarse[str(step)]={"regular_diagonal_x_east_min_max_m":[decimals(min(regular)),decimals(max(regular))],
            "other_diagonal_x_east_min_max_m":[decimals(min(other)),decimals(max(other))]}
        expect=proof["source_terrain"]["on_shell_east_face_both_triangle_diagonals_min_max_y_m"][str(step)]
        need(np.allclose([min(both),max(both)],expect,rtol=0,atol=4e-6),"height slope proof around actual east asset face")
    need(coarse["4"]["regular_diagonal_x_east_min_max_m"][0]>34.12 and coarse["8"]["regular_diagonal_x_east_min_max_m"][0]>34.18,
         "visual-only or coarse false native support allowed")
    centers=0
    for aa,bb in zip(nodes,nodes[1:]):
        n=math.ceil(math.dist(aa,bb)/.06)+1
        for v in np.linspace(0.,1.,n):
            p=(aa[0]+v*(bb[0]-aa[0]),aa[1]+v*(bb[1]-aa[1]))
            need(abs(t.piece(p,2,"stock_regular")-34.)<1e-9 and t.rdist(p)[0]>4.5 and
                 all(-300<x<-200 and 747<z<853 for x,z in [p]),"real outside foot route leaves source dry flat grid")
            centers+=1
    shoulder=(-234.7,810.4);edge=(-235.,810.4);road=(-238.,810.4)
    need(all(abs(t.road(v)[0]-d)<1e-8 and t.road(v)[2:]==(3.,"chikal_loop") for v,d in zip((shoulder,edge,road),(3.3,3.,0.))),
         "final join no longer on true #90 stock east loop")
    # Stock source also uses this east lane during the delivery loop; no
    # static check can reserve right-of-way or make that original trip disappear.
    delivery=git(a.stock_git,"cat-file","blob",STOCK+":game/rural_delivery.gd")
    need(blob(delivery)=="242cc3622c59d7f7ae65f09fd4eb2fc17ad49e4e","actual #90 stock delivery path")
    quote(delivery.decode(),"Vector3(-238,34,826)","Vector3(-238,34,800)")
    ext=cover(s,z,rich,art,pieces,proof,m)
    quote(s["world_save"],"game.player.global_position=value.player.position+Vector3.UP*.06")
    quote(s["player"],"capsule.radius = 0.29","_standing_height := 1.74")
    before=(-208.,34.,797.);after=(-208.,34.06,797.)
    need(abs(t.piece((-208.,797.),2,"stock_regular")-34.)<1e-9 and
        all(gap(grow((-208.,797.,-208.,797.),.29),q)>0 for q in (
       (-231.0,794.85,-215.9,805.15),(-234.,815.,-208.,833.))),"the old stock source position is not a valid dry witness")
    local=np.asarray(after)-CENTER
    hit=[]
    for box in c["proxies"]:
        lo=np.asarray(box["min"]); hi=np.asarray(box["max"])
        r0=math.hypot(max(lo[0]-local[0],local[0]-hi[0],0.),max(lo[2]-local[2],local[2]-hi[2],0.))
        if r0<.29 and local[1]+.29<hi[1] and local[1]+1.74-.29>lo[1]:hit.append(box["tag"])
    need("rear" in hit and plan["limits"]["continue"] is False and plan["limits"]["lan"] is False,
         "true stock +.06 restoration wall conflict or mount scope drift")
    need(plan["verified_open_minutes_local_game_day"]==[480,1020] and "fictional rural reception" in plan["interactive_scope_future"],
         "fictional role or exact expected reception hours drifted")
    out={"schema":"orom.lr106.suman-alternate-independent-geometry/1","verdict":"ACCEPT_EXACT_DRY_SOURCE_GEOMETRY_ONLY_ALL_NATIVE_AND_SERVICE_HELD",
      "owner_cut":CUT,"stock_public_head":STOCK,"stock_public_tree":TREE,"source_plan_sha256":FILES["alternate-clinic-site.json"],
      "source_evidence_sha256":FILES["clinic-alternate-source-proof.json"],"source_manifest_sha256":FILES["freeze-manifest.json"],
      "independent_stock_git_blobs":len(G)+1,"raw_asset_checks":assets,"fixed_proxy_centered_margin_m":fixed,
      "geometry_taper_and_centreline":corridor,"stock_world_2m_required_cells_unobserved":sorted(cells),
      "source_tiers":physical,"source_actual_regularity_and_dual_triangle_shape":coarse,
      "verified_outdoor_31m_source_continuous_samples":centers,"separate_crosscut_lists":ext,
      "old_source_pose_not_user_save":{"original_xyz_m":before,"stock_restore_xyz_m":after,"actual_overlapping_new_proxies":hit},
      "stock_delivery_still_crosses_public_route_join":True,"native_engine_ran":False,"map_registered":False,
      "service_staff_or_real_reception_live":False,"profile_edit":False,"placement_granted":False}
    print(json.dumps(out,sort_keys=True,ensure_ascii=False,separators=(",",":")))

if __name__=="__main__":main()
