"""Exact #90 Чикал terrain/road and protected envelopes for two source plots."""
from __future__ import annotations
import math
import re
import struct

NUM=re.compile(r"-?(?:\d+(?:\.\d*)?|\.\d+)")
CHEKAL=(-250.0,800.0,34.0)
BRIDGES=((-147.7,999.791304347826,38.0,115.0,120.0),
         (-83.2352941176471,402.352941176471,68.0,-80.0,120.0),
         (-27.5704225352113,312.077464788732,38.0,-45.0,85.0))

def need(c,m):
    if not c:raise ValueError(m)
def clamp(a,b,x):return max(a,min(x,b))
def blend(a,b,t):return a+(b-a)*t
def smooth(a,b,x):
    q=clamp(0,1,(x-a)/(b-a));return q*q*(3-2*q)

def vectors(source,kind):
    return [tuple(map(float,NUM.findall(p))) for p in re.findall(kind+r"\(([^)]+)\)",source)]

def segment(location,a,b):
    x,z=location
    dx,dz=b[0]-a[0],b[2]-a[2]
    t=clamp(0,1,((x-a[0])*dx+(z-a[2])*dz)/max(dx*dx+dz*dz,.001))
    return math.hypot(x-a[0]-dx*t,z-a[2]-dz*t),blend(a[1],b[1],t)

def bridge_frame(p,entry):
    x,z=p;cx,cz,_,dx,dz=entry
    l=math.hypot(dx,dz)
    return ((x-cx)*dz-(z-cz)*dx)/l,((x-cx)*dx+(z-cz)*dz)/l

def stock_road_center(x,z,c):
    cx,cz,_=c
    return abs(math.hypot(x-cx,max(abs(z-cz)-26,0))-12)

class Source:
    def __init__(self,source):
        layout=source.split("const VILLAGES :=",1)[1].split("const BASE_ROADS :=",1)[0]
        rv=r'\{"id":"(bogiston|chashmasor)","name":"[^"]+","center":Vector2\(([^)]+)\),"level":([.\d]+),"region":Rect2i\([^)]*\),(.*?)\]\s*,\s*"community":Vector2\(([^)]+)\)'
        found=re.findall(rv,layout,re.S)
        need(len(found)==2,"stock village definitions changed")
        self.villages={}
        self.occupied={}
        for name,coord,y,home,com in found:
            x,z=map(float,NUM.findall(coord))
            self.villages[name]=(x,z,float(y))
            if name=="bogiston":
                for key,at,owner in re.findall(r'\{"id":"([^"]+)".*?"center":Vector2\(([^)]+)\),"household":"([^"]+)"\}',home):
                    self.occupied[key]=(*map(float,NUM.findall(at)),owner)
                self.occupied["bog_bakery_service"]=(*map(float,NUM.findall(com)),None)
        need(self.villages["bogiston"]==CHEKAL and len(self.occupied)==4,"exact three homes + bakery site required")
        base=source.split("const BASE_ROADS :=",1)[1].split("const RIDGE_ENTRY_Z :=",1)[0]
        self.roads=[(m[1],float(m[2]),vectors(m[3],"Vector3")) for m in re.finditer(
                    r'\{"id":"([^"]+)",[^\n]+?"width":([\d.]+),"points":\[(.*?)\]\}',base,re.S)]
        self.stream=vectors(source.split("const STREAM :=",1)[1].split("const BASE_LANDMARKS :=",1)[0],"Vector3")
        need(len(self.roads)==4 and len(self.stream)==20 and all(len(x[2])>=2 for x in self.roads),"stock terrain networks changed")
        first=self.roads[0]
        need(first[0]=="valley" and first[1]==3.3 and (-250.,34.,752.) in first[2] and
             first[2][first[2].index((-250.,34.,752.))+1]==(-250.,34.,848.),"exact axial segment absent")

    def distances(self,x,z):
        for tag,width,points in self.roads:
            for a,b in zip(points,points[1:]):
                d,y=segment((x,z),a,b)
                yield d,y,width,tag
        for tag,c in self.villages.items():
            yield stock_road_center(x,z,c),c[2],3.0,tag+"_stock_loop"

    def nearest_stock_road(self,x,z):
        return min(self.distances(x,z),key=lambda q:q[0])

    def carriageway_margin(self,x,z):
        # Avoid the union of real truck lanes, not merely the source's
        # nearest-centre terrain tint choice where different widths overlap.
        return min(d-w for d,_,w,_ in self.distances(x,z))

    def channel(self,x,z):
        return min(segment((x,z),a,b) for a,b in zip(self.stream,self.stream[1:]))

    def grade(self,x,z):
        # This model covers the exact #90 landform/physical-chunk domain of
        # Чикал's north terrace only. It fails closed if moved into Shore,
        # bridge/canal, ridge or a different asset/provisional corridor.
        need(-318<=x<=-190 and 728<=z<=874,"outside checked Chikal terrain domain")
        sin,cos=math.sin,math.cos
        rise=max(z-180,0)*.050
        valley=sin(z*.0037)*95-70
        ridge=clamp(0,1.4,abs(x-valley)/680)**2*(38+z*.055)
        hills=sin(x*.009+z*.005)*7+cos(x*.018-z*.011)*3.6+sin(x*.041+z*.019)*.75
        y=7+rise+ridge+hills
        for cx,cz,ly in self.villages.values():
            y=blend(y,ly,1-smooth(48,76,max(abs(x-cx),abs(z-cz))))
        orchard=1-smooth(49,82,math.hypot(x+380,z-718))
        y=blend(y,29+sin(z*.027)*.45,orchard)
        d,water=self.channel(x,z)
        bank=clamp(15,85,abs(y-water)*2.4+9)
        y=blend(y,water-.30,1-smooth(1.7,bank,d))
        road_dist,road_y,road_width,_=self.nearest_stock_road(x,z)
        verge=clamp(15,95,abs(y-road_y)*2.8+11)
        y=blend(y,road_y,1-smooth(road_width,road_width+verge,road_dist))
        local_x,local_z=bridge_frame((x,z),BRIDGES[0])
        cut=(1-smooth(13,19,abs(local_z)))*(1-smooth(4.3,8,abs(local_x)))
        y=blend(y,min(y,water-.35),cut)
        # Legacy/coast transition weight is identically zero in our domain.
        need(math.hypot(x-clamp(-120,120,x),z-clamp(-24,216,z))>=48 and z<=1792,
             "not a stock flat-domain candidate")
        return blend(y,min(y,water-.42),1-smooth(1.8,4.5,d))

    def no_water_or_bridge(self,x,z):
        if self.channel(x,z)[0]<=1.65:return False
        for item in BRIDGES:
            lateral,along=bridge_frame((x,z),item)
            if abs(lateral)<3.8 and abs(along)<item[2]/2:return False
        return True

    def physical_grid_vertices(self,rect,step=2):
        a,b=rect
        ix,iz=math.floor((a[0]+768)/step),math.floor((a[1]+24)/step)
        jx,jz=math.ceil((b[0]+768)/step),math.ceil((b[1]+24)/step)
        return [(i*step-768,j*step-24) for i in range(ix,jx+1) for j in range(iz,jz+1)]

    def physics_height(self,x,z):
        # At the tested planes every regular LOD0 HeightMapShape3D
        # quad's four vertices match exactly (therefore diagonal invariant).
        i=math.floor((x+768)/2)*2-768
        j=math.floor((z+24)/2)*2-24
        vertices=[self.level_sample(u,v,2) for u in (i,i+2) for v in (j,j+2)]
        need(max(vertices)-min(vertices)<1e-6,"tested collision quad isn't planar")
        return vertices[0]

    def level_sample(self,x,z,step):
        return struct.unpack("<f",struct.pack("<f",self.grade(x,z)/step))[0]*step

def rect_distance(a,b):
    return math.hypot(*(max(q-s,u-r,0) for q,r,u,s in zip(*a,*b)))

def overlap_rect(a,b):
    lo=tuple(max(u,v) for u,v in zip(a[0],b[0]));hi=tuple(min(u,v) for u,v in zip(a[1],b[1]))
    return (lo,hi) if all(u<v for u,v in zip(lo,hi)) else None

def route_pieces(g,plot):
    knots=plot["stock_verge_route_xz"]
    at=g.xform(plot,(plot["gate_x"],-g.BASE,plot["shoulder_z"]))
    need(len(knots)>=3 and abs(knots[0][0]-at[0])<1e-8 and abs(knots[0][1]-at[2])<1e-8,
         "dogleg does not link the exact apron toe")
    pieces=[]
    for a,b in zip(knots,knots[1:]):
        need(a!=b and (a[0]==b[0] or a[1]==b[1]),"pedestrian route must be a bounded cardinal through-stock-ground dogleg")
        pieces.append(((min(a[0],b[0])-.50,min(a[1],b[1])-.50),(max(a[0],b[0])+.50,max(a[1],b[1])+.50)))
    return pieces

def area(g,plot,tier):
    areas={}
    for key in ("near","far"):
        areas[key]=g.rect_world(plot,g.xz(tier[key].box))
    lot=g.minmax([*areas["near"],*areas["far"]])
    pave=g.rect_world(plot,g.apron_box(plot))
    plaque=g.rect_world(plot,g.xz(g.plaque_shape(plot)))
    route=route_pieces(g,plot)
    pieces={"source_household_lot":lot,"short_gate_apron":pave,"fitted_sign":plaque}
    pieces.update({f"stock_flat_foot_leg_{i+1}":item for i,item in enumerate(route)})
    outer=g.minmax(point for item in pieces.values() for point in item)
    return lot,pave,outer,pieces

def road_clearance(source,rect,mesh=.15):
    a,b=rect
    steps=[max(1,math.ceil((hi-lo)/mesh)) for lo,hi in zip(a,b)]
    deficit=.5*math.hypot(*((hi-lo)/n for lo,hi,n in zip(a,b,steps)))
    samples=[(a[0]+(b[0]-a[0])*i/steps[0],a[1]+(b[1]-a[1])*j/steps[1])
             for i in range(steps[0]+1) for j in range(steps[1]+1)]
    m=min(source.carriageway_margin(x,z) for x,z in samples)-deficit
    return m,len(samples)

def ground_test(g,source,plot,tier,protected,locks):
    lot,path,envelope,pieces=area(g,plot,tier)
    need(all(-300<x<-200 and 752<=z<853 for x,z in (envelope[0],envelope[1])),"site outside authored Chikal reserve domain")
    for piece,rect in pieces.items():
        for tag,old in {**protected,**locks}.items():
            need(rect_distance(rect,old)>0.01,"site overlaps reserved or stock parcel: "+piece+" versus "+tag)
    lot_gate,n1=road_clearance(source,lot)
    path_gate,n2=road_clearance(source,path)
    need(lot_gate>.40 and path_gate>.32,f"lot or pedestrian strip in an existing road envelope: {lot_gate:.6f}/{path_gate:.6f}")
    foot={key:road_clearance(source,rect) for key,rect in pieces.items() if key.startswith("stock_flat_foot_leg_")}
    need(all(rect_distance(pieces[key],lot)>.48 for key in foot),"verge dogleg could clip the candidate's own house or wall")
    need(all(bound>.23 for bound,_ in foot.values()),f"a street dogleg enters stock lane: {foot}")
    # Inspect every collision lattice corner (not a centerline or shortcut).
    supports=source.physical_grid_vertices(envelope,2)
    need(all(source.no_water_or_bridge(x,z) and abs(source.level_sample(x,z,2)-34)<1e-7 for x,z in supports),"land has unsuitable real 2 m collision support")
    d=math.hypot(envelope[1][0]-envelope[0][0],envelope[1][1]-envelope[0][1])
    walk_distance=sum(math.dist(a,b) for a,b in zip(plot["stock_verge_route_xz"],plot["stock_verge_route_xz"][1:]))
    need(d<=38 and walk_distance<=27,"yard or access artificially stretches beyond one plot")
    want=34+g.BASE
    need(abs(plot["center_m"][1]-want)<1e-8,"compound changed exact ground datum")
    require_exclusion=lambda p:abs(p[0]+250)<50 and abs(p[1]-800)<53
    need(all(require_exclusion(p) for p in supports),"stock tree exclusion not pinned across physics parcel")
    pins=g.xform(plot,(plot["gate_x"],-.024,plot["lot_front_z"]+.10))
    toe=g.xform(plot,(plot["gate_x"],-g.BASE,plot["shoulder_z"]))
    w=plot["stock_verge_route_xz"][-1]
    shoulder=(w[0],34.0,w[1])
    nearest=source.nearest_stock_road(shoulder[0],shoulder[2])
    need(nearest[3]=="bogiston_stock_loop" and nearest[0]-nearest[2]>.35 and nearest[0]-nearest[2]<1.6,
         "foot path landed in vehicle lane or away from road verge")
    # The downhill link terminates on untouched walkable verge. Verify the
    # short final connection on the actual endcap to its existing gravel
    # boundary separately (never automatic/AI traffic crossing authority).
    cx,cz=-250.0,774.0
    hx,hz=w[0]-cx,w[1]-cz
    radius=math.hypot(hx,hz)
    gravel=(cx+hx*14.97/radius,cz+hz*14.97/radius)
    join=((min(w[0],gravel[0])-.425,min(w[1],gravel[1])-.425),
          (max(w[0],gravel[0])+.425,max(w[1],gravel[1])+.425))
    need(stock_road_center(*gravel,CHEKAL)<3.0 and math.dist(gravel,w)<1.66,
         "verge has no short continuous traversal to existing gravel")
    need(all(rect_distance(join,other)>.01 for other in [*protected.values(),*locks.values()]),
         "stock gravel join cuts through a reserved owner envelope")
    join_support=source.physical_grid_vertices(join,2)
    need(all(source.no_water_or_bridge(x,z) and abs(source.level_sample(x,z,2)-34)<1e-7 for x,z in join_support),
         "native terrain vertices at the gravel threshold are not level")
    dogleg_intervals=2*sum(math.ceil(math.dist(a,b)/.048) for a,b in zip(plot["stock_verge_route_xz"],plot["stock_verge_route_xz"][1:]))
    tests_away={
      "actual_lod0_support_count":len(supports),
      "collision_cells":[[x,z] for x,z in sorted({(int((x+768)//64),int((z+24)//64)) for x,z in supports})],
      "road_rect_bound_samples":n1+n2+sum(count for _,count in foot.values()),
      "stock_ground_dogleg_clearance_m_by_leg":{key:round(val[0],6) for key,val in foot.items()},
      "stock_ground_dogleg_length_m":round(walk_distance,6),
      "stock_ground_dogleg_walk_knots_xz":plot["stock_verge_route_xz"],
      "short_apron_toe_m":[round(q,6) for q in toe],
      "quantized_level_m":34.0,
      "grade_influence_isolated":all(source.channel(x,z)[0]>clamp(15,85,abs(34-source.channel(x,z)[1])*2.4+9)
                                   and math.hypot(x+380,z-718)>82 for x,z in supports),
      "min_beyond_stock_channel_blend_margin_m":round(min(d-clamp(15,85,abs(34-y)*2.4+9)
                 for d,y in (source.channel(x,z) for x,z in supports)),6),
      "nearest_road_at_foot_link":nearest[3],
      "distance_from_existing_gravel_edge_at_link_m":round(nearest[0]-nearest[2],6),
      "real_road_clear_of_yard_m_conservative":round(lot_gate,6),
      "real_road_clear_of_paving_m_conservative":round(path_gate,6),
      "flat_grade_far_render_claimed":False,
      "stock_bounds_gap_m":round(min(rect_distance(r,q) for r in pieces.values() for q in protected.values()),6),
      "reserved_cross_cut_gap_m":round(min(rect_distance(r,q) for r in pieces.values() for q in locks.values()),6),
      "reservation_margins_m":{key:round(min(rect_distance(r,other) for r in pieces.values()),6) for key,other in locks.items()},
      "separate_actual_scope_rectangles_xz":pieces,
      "map_pin_candidate_m":[round(q,6) for q in pins],
      "foot_link_candidate_m":[round(q,6) for q in shoulder],
      "short_existing_gravel_handoff_m":[round(gravel[0],6),34.0,round(gravel[1],6)],
      "distance_from_verge_to_existing_gravel_handoff_m":round(math.dist(gravel,w),6),
      "gravel_handoff_support_count":len(join_support),
      "bounded_stock_ground_dogleg_intervals_both_ways":dogleg_intervals,
      "lot_bounds_xz":lot,"walk_spur_bounds_xz":path,"full_scope_envelope_xz":envelope
    }
    need(tests_away["grade_influence_isolated"],"lattice close to creek or orchard blend")
    return tests_away
