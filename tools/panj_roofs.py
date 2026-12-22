"""Mapped-envelope pitched roof typologies for the named Rudaki corridor.

No source has a roof shape for the selected outlines. Restrict to convex footprints
and never extend the upgrade beyond a source structural outline in the horizontal plane.
Roof seats are smaller than the roof envelope, making an actual modeled overhanging
soffit without claiming legal parcels or pushing eaves into the neighboring building.
"""
from math import atan2, cos, pi, sin, tan, hypot
from collections import Counter
from fresh_frontage import names_match, nearest, crosshit, inside, pair, boxcells

MAX_ROOFS=72
MAX_DISTANCE_M=111.
FINISHES=(
    ('Panj weathered silver-zinc',(.165,.183,.186),.61),
    ('Panj cooled slate galvanized steel',(.095,.155,.165),.57),
    ('Panj old moss-grey steel',(.144,.174,.126),.61),
    ('Panj dusty fired dark tile',(.213,.121,.078),.74),
    ('Panj faded clay-red tile',(.287,.146,.108),.69),
    ('Panj old carbon metal flashings',(.084,.093,.096),.58),
    ('Panj shade under timber eave',(.267,.218,.172),.74),
)

def area(poly):
    return .5*sum(a[0]*b[1]-a[1]*b[0] for a,b in zip(poly,poly[1:]+poly[:1]))

def cross(a,b,c):
    return (b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0])

def convex(poly):
    return all(cross(a,b,c)>=-1.e-6 for a,b,c in zip(poly,poly[1:]+poly[:1],poly[2:]+poly[:2]))

def within(p,r,epsilon=1.e-6):
    return all(cross(a,b,p)>=-epsilon for a,b in zip(r,r[1:]+r[:1]))

def envelope(ring):
    # Test fitted oriented boxes and symmetry. Do not span the open courtyards
    # of concave outlines with a false ceiling. Slightly skew convex lots only
    # receive a roof when at least 85% of the mapped footprint remains covered.
    best=None; original=area(ring)
    for p,q in zip(ring,ring[1:]+ring[:1]):
        length=hypot(q[0]-p[0],q[1]-p[1])
        if length<.6:continue
        dx,dy=(q[0]-p[0])/length,(q[1]-p[1])/length
        coords=[(x*dx+y*dy,-x*dy+y*dx) for x,y in ring]
        t,u=zip(*coords)
        lt,rt,lu,ru=min(t),max(t),min(u),max(u)
        size=(rt-lt)*(ru-lu)
        if best is None or size<best[0]:best=(size,dx,dy,lt,rt,lu,ru)
    if best is None:return None
    _area,dx,dy,lt,rt,lu,ru=best
    if rt-lt<ru-lu:
        dx,dy=-dy,dx
        lt,rt,lu,ru=lu,ru,-rt,-lt
    L,W=rt-lt,ru-lu
    if not (4.6<=L<=33 and 3.05<=W<=15 and L*W>=19.):return None
    mt,mu=(rt+lt)/2,(ru+lu)/2
    def world(t,u):return dx*t-dy*u,dy*t+dx*u
    for attempt in range(12):
        inset=.026+attempt*.022
        t0,t1,u0,u1=lt+inset,rt-inset,lu+inset,ru-inset
        if (t1-t0)*(u1-u0)<original*.85:return None
        outline=[world(t0,u0),world(t1,u0),world(t1,u1),world(t0,u1)]
        if all(within(p,ring) for p in outline):return (dx,dy,t0,t1,u0,u1,outline,original)
    return None

def plan(data):
    named=[r for r in data['roads'] if names_match(r.get('osm_tags',{}))]
    explicit={str(i) for i in data.get('frontage_design_way_ids',[])}
    core=[r for r in data['roads'] if str(r['id']) in explicit and r not in named]
    segments=[(a,b) for r in [*named,*core] for a,b in zip(r['points'],r['points'][1:])]
    if not segments:return {}
    choices=[]
    nearby={}
    for t in data["buildings"]:
        vs=t["ring"]
        if len(vs)<3:continue
        xs,ys=zip(*(p[:2] for p in vs))
        for cell in boxcells((min(xs),min(ys)),(max(xs),max(ys))):nearby.setdefault(cell,[]).append((int(t["id"]),vs))
    def rd(p):return min(nearest(p[0],p[1],a,b)[0] for a,b in segments)
    for row in data['buildings']:
        ident=int(row['id']);tags=row.get('tags',{})
        if tags.get('roof:shape')=='flat' or tags.get('building') in ('religious','mosque','church','stadium','tower'):continue
        if not 2.5<=row['height_m']<=8.1:continue
        raw=[tuple(p[:2]) for p in row['ring']]
        ring=[p for i,p in enumerate(raw) if p!=raw[i-1]]
        if len(ring)<4 or len(ring)>12:continue
        if area(ring)<0:ring.reverse()
        if not convex(ring):continue
        center=[sum(p[i] for p in ring)/len(ring) for i in (0,1)]
        distance=rd(center)
        if distance>MAX_DISTANCE_M:continue
        # A segment capsule is convex; requiring every boundary point to lie
        # in a single source capsule keeps the full area inside 111 m as well.
        if not any(all(nearest(*p,a,b)[0]<=MAX_DISTANCE_M for p in ring) for a,b in segments):continue
        approved=envelope(ring)
        if approved is None:continue
        dx,dy,t0,t1,u0,u1,outline,total=approved
        L,W=t1-t0,u1-u0
        xs,ys=zip(*outline); neighbor={}
        for cell in boxcells((min(xs),min(ys)),(max(xs),max(ys))):
            neighbor.update((other,vs) for other,vs in nearby.get(cell,[]) if other!=ident)
        if any(any(inside(p,vs) for p in outline) or any(inside(p,outline) for p in vs)
               or any(crosshit(a,b,c,d) for a,b in pair(outline) for c,d in pair(vs))
               for vs in neighbor.values()):continue
        h=(ident^(ident>>11))%89
        profile='hip' if (tags.get('roof:shape') in ('hipped','pyramidal') or h%7<3) else 'gable'
        if tags.get('roof:shape') in ('gable','gabled'):profile='gable'
        # Very elongated roofs are more economically plausible as gables.
        if L/W>=3.1:profile='gable'
        tilt=(16.,20.,23.,26.,19.,22.)[h%6]
        lift=min(2.75,(W*.5)*tan(tilt*pi/180.))
        choice=dict(id=ident,frame=(dx,dy,t0,t1,u0,u1),source=ring,approved_outline=outline,
                    roof_baseline=max(p[2] for p in row['ring'])+row['height_m'],
                    profile=profile,lift=lift,finish=(h//3)%5,road_distance=distance,
                    covered_area_ratio=L*W/total,pitch=tilt)
        choices.append((distance,ident,choice))
    return dict((i,v) for _,i,v in sorted(choices)[:MAX_ROOFS])

def materials(mats,mat):
    k=len(mats)
    mats.extend(mat(*m) for m in FINISHES)
    return k

def detail(emit,key,roof,k,wall_index):
    dx,dy,t0,t1,u0,u1=roof['frame'];L,W=t1-t0,u1-u0
    mid=(u0+u1)*.5;top=roof['roof_baseline']; e=top+.136
    lift=roof['lift'];peak=e+lift
    hip=roof['profile']=='hip'
    setback=min(W*.43,L*.28) if hip else 0.
    a,b=t0+setback,t1-setback
    color=roof['finish']+k
    spent=Counter()
    def v(t,u,z):return (dx*t-dy*u,dy*t+dx*u,z)
    def add(verts,faces,m):
        assert all(within(p,roof['source']) for p in verts)
        emit(key,verts,faces,m)
        spent['roof_vertices']+=len(verts); spent['roof_triangles']+=sum(len(f)-2 for f in faces)
    def frame(t0,t1,u0,u1,z):
        return (v(t0,u0,z),v(t1,u0,z),v(t1,u1,z),v(t0,u1,z))
    # Lower roof body is inset 130 mm from the eave edge: actual horizontal
    # overhang and angled roof above it, but no projection past the mapped wall
    # line. The stock slab stays underneath as the closed shell's protected deck.
    lower=frame(t0+.13,t1-.13,u0+.13,u1-.13,top+.008)
    upper=frame(t0+.13,t1-.13,u0+.13,u1-.13,e-.039)
    outside=frame(t0,t1,u0,u1,e-.063)
    fascia=frame(t0,t1,u0,u1,e)
    faces=[]; mats=[]
    for i in range(4):
        j=(i+1)%4
        faces.extend([(i,j,4+j,4+i),(4+i,4+j,8+j,8+i),(8+i,8+j,12+j,12+i)])
        mats.extend([wall_index,k+6,k+5])
    add(lower+upper+outside+fascia,faces,mats)
    pts=fascia+(v(a,mid,peak),v(b,mid,peak))
    if hip:
        add(pts,[(0,1,5,4),(1,2,5),(2,3,4,5),(3,0,4)],[color]*4)
    else:
        add(pts,[(0,1,5,4),(2,3,4,5),(1,2,5),(3,0,4)],[color,color,wall_index,wall_index])
    def slope(t,side,alpha,dz=0.):
        # Following roof water fall, lines slope to an inset ridge on hipped roofs.
        rr=max(a,min(b,t))
        uu=u0 if side<0 else u1
        return v(t+(rr-t)*alpha,uu+(mid-uu)*alpha,e+alpha*lift+dz)
    def bead(t,side,width,rise):
        verts=[slope(t-width,side,.055,.004),slope(t+width,side,.055,.004),
               slope(t+width,side,.953,.004),slope(t-width,side,.953,.004),
               slope(t,side,.055,rise),slope(t,side,.953,rise)]
        faces=[(0,4,5,3),(4,1,2,5)] if side<0 else [(3,5,4,0),(5,2,1,4)]
        add(verts,faces,[k+5,k+5]);spent['standing_seams']+=1
    # When roof seams are very distant, their current triangle cost is still under
    # the corridor budget. No tiling textures amortized with proprietary aerial imagery.
    n=max(5,min(24,int(L/(.69 if roof['finish']<3 else .88))))
    for j in range(1,n):
        t=t0+j*L/n
        for side in (-1,1):
            bead(t,side,.011 if roof['finish']<3 else .010,.017 if roof['finish']<3 else .014)
    # Folded ridge-cap strip on the two upper slopes, inset at either end.
    half=.072; d=lift*half/(W*.5); end=.057
    if b-a>.25:
        add([v(a+end,mid-half,peak-d+.01),v(b-end,mid-half,peak-d+.01),
             v(b-end,mid,peak+.036),v(a+end,mid,peak+.036),
             v(b-end,mid+half,peak-d+.01),v(a+end,mid+half,peak-d+.01)],
            [(0,1,2,3),(3,2,4,5)],[k+5,k+5])
    return spent
