"""Exact stock #90 Debland land/loop and source-only placement corridor replay."""
from __future__ import annotations
from functools import lru_cache
import math
import re
import struct

SITE="chashmasor"
CX,CZ,LEVEL=280.,1530.,92.
RADIUS=.425
OUTSIDE_STEP=.038
BOX_MARGIN=.50
COLLISION_EPS=.000025
NUM=r"-?(?:\d+(?:\.\d*)?|\.\d+)"
BRIDGES=((-147.7,999.791304347826,38.,115.,120.),
         (-83.2352941176471,402.352941176471,68.,-80.,120.),
         (-27.5704225352113,312.077464788732,38.,-45.,85.))
MODES=(2,4,8)

def need(condition,message):
    if not condition: raise ValueError(message)

def f32(x):
    return struct.unpack("<f",struct.pack("<f",x))[0]

def clamp(lo,hi,v): return min(hi,max(lo,v))
def interp(a,b,t): return a+(b-a)*t
def smooth(a,b,v):
    t=clamp(0.,1.,(v-a)/(b-a))
    return t*t*(3.-2.*t)
def vec(text):
    return tuple(map(float,re.findall(NUM,text)))
def scan_vectors(text,key):
    return [vec(raw) for raw in re.findall(key+r"\(([^)]+)\)",text)]

def bounds(points):
    a=tuple(zip(*points))
    return tuple(map(min,a)),tuple(map(max,a))

def rect(a,b):
    return (tuple(map(min,zip(a,b))),tuple(map(max,zip(a,b))))

def rect4(values):
    need(len(values)==4 and all(type(x) in (float,int) and math.isfinite(x) for x in values),"invalid reserved numbers")
    x,z,X,Z=values
    need(x<X and z<Z,"invalid reserved rectangle")
    return (x,z),(X,Z)

def rect_code(text):
    x,z,w,h=vec(text)
    return rect4([x,z,x+w,z+h])

def inflate(box,d):
    return tuple(v-d for v in box[0]),tuple(v+d for v in box[1])

def distance(a,b):
    return math.hypot(*(max(lo-hi2,lo2-hi,0.) for lo,hi,lo2,hi2 in zip(*a,*b)))

def segment(p,a,b):
    dx,dz=b[0]-a[0],b[2]-a[2]
    t=clamp(0.,1.,((p[0]-a[0])*dx+(p[1]-a[2])*dz)/max(dx*dx+dz*dz,.001))
    return math.hypot(p[0]-a[0]-dx*t,p[1]-a[2]-dz*t),interp(a[1],b[1],t)

def loop(x,z,cx=CX,cz=CZ):
    return abs(math.hypot(x-cx,max(abs(z-cz)-26.,0.))-12.)

def bridges(x,z,item):
    bx,bz,length,dx,dz=item
    span=math.hypot(dx,dz)
    return ((x-bx)*dz-(z-bz)*dx)/span,((x-bx)*dx+(z-bz)*dz)/span,length

class Survey:
    def __init__(self,source):
        part=source.split("const VILLAGES :=",1)[1].split("const BASE_ROADS :=",1)[0]
        fields=list(re.finditer(r'\{"id":"(bogiston|chashmasor)","name":"[^"]+","center":Vector2\(([^)]+)\),'
            +r'"level":([.\d]+),"region":Rect2i\(([^)]+)\),\s*"homes":\[(.*?)\],\s*"community":Vector2\(([^)]+)\),'
            +r'"service":"([^"]+)"',part,re.S))
        need(len(fields)==2,"both stock rural village tables must match")
        self.villages={}
        self.stocks={}
        self.sites={}
        for found in fields:
            name=found[1]
            self.villages[name]=(*vec(found[2]),float(found[3]))
            self.sites[name]=rect_code(found[4])
            for home,at,owner in re.findall(r'\{"id":"([^"]+)",[^}]+?"center":Vector2\(([^)]+)\),"household":"([^"]+)"',found[5]):
                need(home not in self.stocks,"stock home identity collision")
                self.stocks[home]=(*vec(at),name,owner)
            self.stocks[found[7]]=(*vec(found[6]),name,None)
        need(self.villages=={"bogiston":(-250.,800.,34.),SITE:(CX,CZ,LEVEL)}
             and len(self.stocks)==8 and len([k for k in self.stocks if self.stocks[k][2]==SITE])==4,
             "must retain all original rural homes, bakery and workshop")
        body=source.split("const BASE_ROADS :=",1)[1].split("const RIDGE_ENTRY_Z :=",1)[0]
        self.roads=[(k,float(w),scan_vectors(values,"Vector3")) for k,w,values in re.findall(
                    r'\{"id":"([^"]+)",[^\n]+?"width":([.\d]+),"points":\[(.*?)\]\}',body,re.S)]
        self.channel=scan_vectors(source.split("const STREAM :=",1)[1].split("const BASE_LANDMARKS :=",1)[0],"Vector3")
        need([k for k,_,_ in self.roads]==["valley","orchard","spring","meadow"] and len(self.channel)==20 and
             self.roads[0][2][-2:]==[(280.,92.,1482.),(280.,92.,1578.)] and
             self.roads[2][2][:2]==[(280.,92.,1578.),(355.,97.,1640.)] and self.roads[3][2][-1]==(324.,92.,1530.),
             "neighbouring stock road/stream input drift")

    def all_roads(self,x,z):
        for tag,w,points in self.roads:
            for a,b in zip(points,points[1:]):
                d,y=segment((x,z),a,b)
                yield d,y,w,tag
        for tag,(cx,cz,y) in self.villages.items():
            yield loop(x,z,cx,cz),y,3.,tag+"_stock_loop"

    @lru_cache(maxsize=100_000)
    def nearest(self,x,z):
        return min(self.all_roads(x,z),key=lambda q:q[0])

    @lru_cache(maxsize=100_000)
    def lane_margin(self,x,z):
        # The grass/soil grading chooses the nearest centerline. Disjointness
        # instead excludes the union of all authored lanes (unequal widths).
        return min(d-w for d,y,w,tag in self.all_roads(x,z))

    @lru_cache(maxsize=10000)
    def water(self,x,z):
        return min((segment((x,z),a,b) for a,b in zip(self.channel,self.channel[1:])),key=lambda q:q[0])

    @lru_cache(maxsize=10000)
    def height(self,x,z):
        # Outside preserved coast blend, below upper watershed and outside
        # backdrop. Only replay the exact bounded southwest/SE plateau domain.
        need(214<=x<=346 and 1460<=z<=1604,"outside verified Debland lattice domain")
        need(math.hypot(x-clamp(-120,120,x),z-clamp(-24,216,z))>=48. and z<=1792.,
             "unexpected legacy/upper ridge influence")
        rise=max(z-180.,0.)*.050
        valley=math.sin(z*.0037)*95.-70.
        ridge=clamp(0.,1.4,abs(x-valley)/680.)**2*(38.+z*.055)
        hills=math.sin(x*.009+z*.005)*7.+math.cos(x*.018-z*.011)*3.6+math.sin(x*.041+z*.019)*.75
        y=7.+rise+ridge+hills
        levels={}
        for tag,(cx,cz,ly) in self.villages.items():
            weight=1.-smooth(48.,76.,max(abs(x-cx),abs(z-cz)))
            y=interp(y,ly,weight)
            levels[tag]=weight
        orchard=1.-smooth(49.,82.,math.hypot(x+380,z-718))
        y=interp(y,29.+math.sin(z*.027)*.45,orchard)
        channel,gauge=self.water(x,z)
        bank=clamp(15.,85.,abs(y-gauge)*2.4+9.)
        y=interp(y,gauge-.30,1.-smooth(1.7,bank,channel))
        road,grade,width,_=self.nearest(x,z)
        verge=clamp(15.,95.,abs(y-grade)*2.8+11.)
        y=interp(y,grade,1.-smooth(width,width+verge,road))
        lateral,along,_=bridges(x,z,BRIDGES[0])
        y=interp(y,min(y,gauge-.35),(1.-smooth(13.,19.,abs(along)))*(1.-smooth(4.3,8.,abs(lateral))))
        return interp(y,min(y,gauge-.42),1.-smooth(1.8,4.5,channel))

    def dry(self,x,z):
        return self.water(x,z)[0]>1.65 and all(abs(lateral)>=3.8 or abs(along)>=l/2.
                 for lateral,along,l in [bridges(x,z,b) for b in BRIDGES])

    def no_decor(self,x,z):
        return abs(x-CX)<50. and abs(z-CZ)<53.

    @staticmethod
    def grid_corner(x,z,step):
        return math.floor((x+768)/step)*step-768,math.floor((z+24)/step)*step-24

    @staticmethod
    def cells(box,step):
        a,b=box
        x,z=Survey.grid_corner(*a,step)
        X,Z=Survey.grid_corner(*b,step)
        return [(i,j) for i in range(x,X+1,step) for j in range(z,Z+1,step)]

    @lru_cache(maxsize=10000)
    def vertex(self,x,z,step):
        y=self.height(x,z)
        return f32(y/step)*step if step==2 else f32(y)

    def interpolation(self,x,z,step):
        i,j=self.grid_corner(x,z,step)
        u,v=(x-i)/step,(z-j)/step
        a,b,c,d=(self.vertex(xx,zz,step) for xx,zz in ((i,j),(i+step,j),(i,j+step),(i+step,j+step)))
        if u+v<=1.:
            return a+(b-a)*u+(c-a)*v
        return d+(c-d)*(1.-u)+(b-d)*(1.-v)

    def grid_stats(self,box,step):
        a,b=box
        cells=self.cells(box,step)
        vertices=set()
        clipped=[]
        for i,j in cells:
            vertices.update((x,z) for x in (i,i+step) for z in (j,j+step))
            xa,za=max(i,a[0]),max(j,a[1]);xb,zb=min(i+step,b[0]),min(j+step,b[1])
            if xa>xb or za>zb:continue
            # The diagonal i+j+step cuts the rectangle. Extrema over each
            # triangle-plane continuation occur on corners or crossings.
            diag=i+j+step
            cross=[(x,diag-x) for x in (xa,xb) if za<=diag-x<=zb]
            cross += [(diag-z,z) for z in (za,zb) if xa<=diag-z<=xb]
            clipped.extend([(x,z) for x in (xa,xb) for z in (za,zb)]+cross)
        y=[self.interpolation(x,z,step) for x,z in clipped]
        need(y and all(self.dry(x,z) for x,z in vertices),"wet or missing source lattice")
        return {"corner_samples":len(vertices),"triangulated_envelope_candidates":len(clipped),
                "m_from_92_range":[round(min(y)-LEVEL,8),round(max(y)-LEVEL,8)],
                "near_lattice_span_m":round(max(y)-min(y),8),
                "source_grid_cells_touched":[list(k) for k in sorted({((x+768)//64,(z+24)//64) for x,z in cells})],
                "true_metre_lattice_vertices":[len(vertices),step]}

def road_lower_bound(source,box,spacing=.13):
    a,b=box
    nx,nz=[max(1,math.ceil((t-s)/spacing)) for s,t in zip(a,b)]
    dx,dz=(b[0]-a[0])/nx,(b[1]-a[1])/nz
    val=min(source.lane_margin(a[0]+dx*i,a[1]+dz*j) for i in range(nx+1) for j in range(nz+1))
    return val-.5*math.hypot(dx,dz),(nx+1)*(nz+1)

def footprint(g,plot,tier,geometry):
    parts={kind:[g.rect_world(plot,g.xz(tier[kind].box))] for kind in ("near","far")}
    # Cover actual raw art *and* every fixed proxy even if no matching triangle
    # protrudes; guard the place as one build compound, not only its walls.
    parts["fixed boxes"]=[g.rect_world(plot,g.xz((v["minimum"],v["maximum"]))) for v in geometry["fixed_boxes"]]
    parts["room ramps"]=[g.rect_world(plot,g.xz(g.minmax(v["vertices"]))) for v in geometry["room_ramp_convex_shapes"]]
    parts["bed envelopes"]=[g.rect_world(plot,g.xz(v["bounds"])) for v in geometry["bed_collision_boxes"]]
    slab=bounds([p for values in parts.values() for value in values for p in value])
    apron=g.rect_world(plot,g.apron_box(plot))
    plaque=g.rect_world(plot,g.xz(geometry["plaque_box"]))
    toe=g.xform(plot,(plot["gate_x"],-g.BASE,plot["shoulder_z"]))
    path=plot["stock_verge_route_xz"]
    need(len(path) in (3,4,5) and all(len(pt)==2 and all(type(a) in (int,float) and math.isfinite(a) for a in pt) for pt in path)
         and math.dist(path[0],(toe[0],toe[2]))<1e-7,"walk does not start at its exact paving toe")
    legs={}
    for idx,(a,b) in enumerate(zip(path,path[1:]),1):
        need(a!=b and (a[0]==b[0] or a[1]==b[1]),"loose or noncardinal unsupported shortcut")
        legs[f"dogleg_{idx}"]=inflate(rect(a,b),BOX_MARGIN)
    end=path[-1]
    dx=end[0]-CX
    need(dx<0,"probe must approach the independently checked west loop")
    hinge=clamp(CZ-26.,CZ+26.,end[1])
    dz=end[1]-hinge
    length=math.hypot(dx,dz)
    target=(CX+dx*14.97/length,hinge+dz*14.97/length)
    grace=inflate(rect(end,target),BOX_MARGIN)
    scopes={"solid_full_bounds":slab,"shared_access_paving":apron,"household_sign_plaque":plaque,**legs,
            "short_source_gravel_handoff":grace}
    return scopes,parts,tuple(toe),target

def verify_ground(g,s,plot,tier,geometry,protected,round_guards):
    scopes, subs, toe, target=footprint(g,plot,tier,geometry)
    outer=bounds([p for box in scopes.values() for p in box])
    # Region includes actual stream-space lattice; no fake graded platform or
    # raising house to keep a bad placement. No new road cut, collision or nav.
    need(230<=outer[0][0] and outer[1][0]<=329.8 and 1486<=outer[0][1] and outer[1][1]<=1576.2,
         "outside reviewed Debland stock plateau plot domain")
    for key,box in scopes.items():
        for claim,old in protected.items():
            d=distance(box,old)
            need(d>.06,"site/path collides with a reserved exact cut: "+key+" vs "+claim)
        for claim, (at, radius) in round_guards.items():
            need(distance(box,(at,at))-radius>.06,"site/path collides with a reserved round guard: "+key+" vs "+claim)
        a,b=box
        for x in (a[0],b[0]):
            for z in (a[1],b[1]):
                need(s.no_decor(x,z),"could touch baseline deterministic tree-decor reservation")
    need(abs(plot["center_m"][1]-(LEVEL+g.BASE))<1e-8,"compound leaves exact stock datum")
    verge=plot["stock_verge_route_xz"][-1]
    nearest=s.nearest(*verge)
    need(nearest[3]==SITE+"_stock_loop" and .56<nearest[0]-nearest[2]<1.48 and
         s.nearest(*target)[3]==SITE+"_stock_loop" and loop(*target)<3.,
         "no bounded existing-gravel handoff from outside the active lane")
    need(all(distance(box,scopes["solid_full_bounds"])>.42 for k,box in scopes.items() if k.startswith("dogleg_")),
         "walking route clips its parcel wall")
    lower={k:road_lower_bound(s,box) for k,box in scopes.items() if k!="short_source_gravel_handoff"}
    need(all(v[0]>(.36 if k.startswith("dogleg_") else .45) for k,v in lower.items()),
         "existing traffic lane crosses planned footprint/access")
    # Physical regular quads at 2 m are exact planar; at 4/8 m the rendered
    # stock plane is measured independently across every clipped triangle.
    support={k:{str(n):s.grid_stats(box,n) for n in MODES} for k,box in scopes.items()}
    for key,each in support.items():
        for step,limits in (("2",COLLISION_EPS),("4",.025),("8",.12)):
            deviation=max(map(abs,each[step]["m_from_92_range"]))
            need(deviation<=limits,f"{step} m terrain/topology excursion {deviation:.6f} m at {key}")
    # Continuous two-way conservative square envelope; exactly check
    # max/min at the literal terrain triangle fragments for each unique cell.
    intervals={}; min_interval_slack=math.inf; how_many=0
    for i,(a,b) in enumerate(zip(plot["stock_verge_route_xz"]+[target],(plot["stock_verge_route_xz"]+[target])[1:])):
        n=math.ceil(math.dist(a,b)/OUTSIDE_STEP)
        handoff=i==len(plot["stock_verge_route_xz"])-1
        for j in range(n):
            a0=tuple(interp(x,y,j/n) for x,y in zip(a,b))
            b0=tuple(interp(x,y,(j+1)/n) for x,y in zip(a,b))
            sample=inflate(rect(a0,b0),RADIUS)
            obstacle=min(min(distance(sample,other) for other in protected.values()),
                         min(distance(sample,(at,at))-radius for at,radius in round_guards.values()))
            need(obstacle>.12,"outdoor continuous body touches a protected lane object")
            if not handoff:
                need(distance(sample,scopes["solid_full_bounds"])>.43,"continuous body clips owned gate surround")
                center=tuple((x+y)*.5 for x,y in zip(a0,b0))
                need(s.lane_margin(*center)-math.hypot(RADIUS+abs(a0[0]-b0[0])*.5,RADIUS+abs(a0[1]-b0[1])*.5)>.25,
                     "continuous stock verge body crosses active lane")
            # Parent rectangular grid supports already prove every point in this
            # subinterval. Check clipping inclusion (including the turn caps).
            assigned=scopes["short_source_gravel_handoff" if handoff else f"dogleg_{i+1}"]
            need(all(l<l2 and h2<h for l,h,l2,h2 in zip(*assigned,*sample)),"bad swept corner/cap")
            min_interval_slack=min(min_interval_slack,obstacle)
        intervals["existing_gravel_join" if handoff else f"dogleg_{i+1}"]=n*2
        how_many+=n*2
    # Native driveway, traffic AI and movement past the recorded edge are not
    # claimed. The old stock route and field geometry were not edited.
    gate=g.xform(plot,(plot["gate_x"],-.024,plot["lot_front_z"]+.10))
    return {"full_scope_bounds_xz":outer,"scope_components_xz":scopes,
            "solid_components_by_source":{k:len(value) for k,value in subs.items()},
            "gate_xyz_m":[round(v,6) for v in gate],"shared_paving_toe_xyz_m":[round(v,6) for v in toe],
            "verge_xyz_m":[verge[0],LEVEL,verge[1]],
            "existing_gravel_edge_xyz_m":[round(target[0],6),LEVEL,round(target[1],6)],
            "unchanged_short_handoff_m":round(math.dist(verge,target),6),
            "measured_ground_tiers_by_component":support,
            "collision_grid_and_regular_triangle_diagonal_from_exact_source":True,
            "ground_collision_objects_allocated":0,
            "continuous_swept_body_waypoints":plot["stock_verge_route_xz"],
            "outdoor_swept_intervals_both_directions":how_many,"swept_by_leg":intervals,
            "outside_walk_m_one_way":round(sum(math.dist(a,b) for a,b in zip(plot["stock_verge_route_xz"],plot["stock_verge_route_xz"][1:])),6),
            "min_continuous_guard_m_to_protected":round(min_interval_slack,6),
            "min_exact_parked_envelope_and_other_reservations_m":round(min(distance(a,b) for a in scopes.values() for b in protected.values()),6),
            "min_guard_by_other_reservation_m":{k:round(min(distance(a,b) for a in scopes.values()),6) for k,b in protected.items()},
            "min_guard_by_stock_tree_and_civic_probe_m":{k:round(min(distance(a,(at,at))-r for a in scopes.values()),6)
                                                         for k,(at,r) in round_guards.items()},
            "road_margin_analytical_boxes":{k:round(v[0],6) for k,v in lower.items()},
            "road_boundary_interval_grid_checks":sum(v[1] for v in lower.values()),
            "native_crossing_traffic_claim":False}

