"""Original outside-only building detailing for real mapped Panj footprints.

All details and assumed floor counts are authored, not surveyed.
Geometry never extends the source structural footprint; only trims project.
"""
import math,collections
from fresh_windows import add_materials, add_window, stable_index, MAX_DETAIL
from fresh_frontage import Frontage

def length(a,b):
    return math.hypot(b[0]-a[0],b[1]-a[1])
def location_distance(px,py,ax,ay,bx,by):
    vx,vy=bx-ax,by-ay
    den=vx*vx+vy*vy
    u=max(0.,min(1.,((px-ax)*vx+(py-ay)*vy)/den)) if den else 0.
    return math.hypot(px-ax-u*vx,py-ay-u*vy),ax+u*vx,ay+u*vy

def describe_scene(data,add,mat,mats):
    """Return audited counts for exterior geometry, no interior geometry."""
    k=len(mats)
    mats.extend([
        mat('Concrete sill / roof lip',(.35,.315,.257),.75),
        mat('Charcoal exterior window recess',(.023,.037,.048),.38),
        mat('Warm powder-coated frames',(.57,.52,.41),.54),
        mat('Painted steel entrance / russet',(.144,.072,.045),.68),
        mat('Painted steel entrance / slate',(.042,.091,.098),.58),
        mat('Raw cement entry steps',(.25,.231,.196),.89),
        mat('Metal roof flashing / weathered gray',(.14,.159,.158),.53),
    ])
    glass=add_materials(mats,mat)
    street=Frontage(data,add,mat,mats)
    # OSM roads only inform which side is plausibly street-facing. Exterior
    # doors remain art direction rather than claiming that the real door is here.
    grid=collections.defaultdict(list)
    size=75
    for road in data['roads']:
        for a,b in zip(road['points'],road['points'][1:]):
            for ix in range(math.floor(min(a[0],b[0])/size),math.floor(max(a[0],b[0])/size)+1):
                for iy in range(math.floor(min(a[1],b[1])/size),math.floor(max(a[1],b[1])/size)+1):
                    grid[ix,iy].append((a[0],a[1],b[0],b[1]))
    counts=collections.Counter()
    center=data.get('window_focus_local_xy_m',(0,0))
    def focus_distance(b):
        ring=b['ring']
        if not ring:return (math.inf, int(b['id']))
        return ((sum(p[0] for p in ring)/len(ring)-center[0])**2
                +(sum(p[1] for p in ring)/len(ring)-center[1])**2, int(b['id']))
    for b in sorted(data['buildings'],key=focus_distance):
        ring=list(b['ring']);sides=list(zip(ring,ring[1:]+ring[:1]))
        area=.5*sum(p[0]*q[1]-q[0]*p[1] for p,q in sides)
        if abs(area)<2.0:continue # avoid detail on very tiny sheds
        if area<0:ring.reverse();sides=list(zip(ring,ring[1:]+ring[:1]))
        robust=[(i,p,q,length(p,q)) for i,(p,q) in enumerate(sides) if length(p,q)>.25]
        if not robust:continue
        bx=sum(p[0] for p in ring)/len(ring);by=sum(p[1] for p in ring)/len(ring)
        gx,gy=math.floor(bx/size),math.floor(by/size)
        near=[s for dx in (-1,0,1) for dy in (-1,0,1) for s in grid[gx+dx,gy+dy]]
        def facing(row):
            _,p,q,l=row
            cx=(p[0]+q[0])*.5;cy=(p[1]+q[1])*.5
            ox,oy=(q[1]-p[1])/l,-(q[0]-p[0])/l
            d,x,y=min((location_distance(cx,cy,*s) for s in near),default=(99.,cx,cy))
            ahead=(x-cx)*ox+(y-cy)*oy
            return (d+(0 if ahead>0 else 25)-.1*min(l,10),-l)
        front=min((row for row in robust if row[3]>=2.9),key=facing,default=None)
        hero_front=front is not None and facing(front)[0]<=21.0
        roof=max(p[2] for p in ring)+b['height_m']
        name=f'Exteriors_{math.floor(bx/384)}_{math.floor(by/384)}'
        id=int(b['id']);floor_count=2 if b['height_m']>=5.5 else 1
        counts['decorated_mapped_buildings']+=1
        for i,p,q,l in robust:
            dx,dy=(q[0]-p[0])/l,(q[1]-p[1])/l;nx,ny=dy,-dx
            z_base=max(p[2],q[2])
            def pos(a,z,o):
                return (p[0]+dx*a+nx*o,p[1]+dy*a+ny*o,z)
            def panel(a,c,lo,hi,o,material):
                if c-a<=.004 or hi-lo<=.004:return
                v=[pos(a,lo,o),pos(c,lo,o),pos(c,hi,o),pos(a,hi,o)]
                add(name,v,[(0,1,2,3)],[material])
            def sill(a,c,z,over,material):
                v=[pos(a,z,.005),pos(c,z,.005),pos(c,z,over),pos(a,z,over)]
                add(name,v,[(3,2,1,0)],[material])
            panel(0,l,roof-.09,roof+.025,.012,k+6)
            sill(0,l,roof+.025,.11,k+6)
            if l<2.15 or roof-z_base<2.28:continue
            isfront=front is not None and i==front[0]
            n=max(1,min(6,int((l-.7)/2.02)))
            width=min(1.22,l/(n+1)*.71)
            entry=None
            if isfront:
                ax=l/(n+1);w=min(1.05,l*.32)
                lo=z_base+.08;hi=min(roof-.25,lo+2.06)
                panel(ax-w*.5-.045,ax+w*.5+.045,lo,hi+.05,.015,k+2)
                panel(ax-w*.5,ax+w*.5,lo+.015,hi,.028,k+3+id%2)
                panel(ax+w*.28,ax+w*.44,lo+.88,lo+.925,.042,k+6)
                if l>3.45 and roof-z_base>2.4:
                    sill(ax-w*.60,ax+w*.60,lo+.015,.26,k+5)
                    sill(ax-w*.65,ax+w*.65,hi+.17,.24,k)
                counts['exterior_door_artwork']+=1
                entry=(ax,w,lo,hi)
            street.facade(name,id,i,p,q,l,pos,z_base,roof,isfront,entry)
            for j in range(n):
                ax=l*(j+1)/(n+1)
                if isfront and j==0 and n==1:continue
                for f in range(floor_count):
                    if f==0 and isfront and j==0:continue
                    lo=z_base+.87+f*2.65;hi=min(lo+1.18,roof-.23)
                    if hi-lo<.48:continue
                    a0,a1=ax-width*.5,ax+width*.5
                    detailed=(isfront and hero_front and width>=.66
                              and counts['exterior_window_recesses']<MAX_DETAIL)
                    variant=stable_index(id,i,j,f)
                    add_window(add,name,pos,a0,a1,lo,hi,k+2,k+1,k,glass+variant,
                               detailed,(id%3==1))
                    counts['exterior_window_artwork']+=1
                    if detailed:counts['exterior_window_recesses']+=1
        counts['roof_edge_treatments']+=len(robust)
    for key,val in street.stats.items():counts["frontage_"+key]=val
    return dict(counts)

