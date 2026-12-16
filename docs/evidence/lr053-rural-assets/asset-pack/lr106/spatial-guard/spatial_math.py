"""Portable geometry for source-only land protection. Coordinates are metres."""
import itertools
import math

EPS = 1e-8


def sub(a,b):
    return (a[0]-b[0],a[1]-b[1])


def cross(a,b,c):
    d,e=sub(b,a),sub(c,a)
    return d[0]*e[1]-d[1]*e[0]


def edges(p):
    return zip(p,p[1:]+p[:1])


def hull(points):
    p=sorted(set(tuple(v) for v in points))
    def half(v):
        h=[]
        for u in v:
            while len(h)>1 and cross(h[-2],h[-1],u)<=EPS: h.pop()
            h.append(u)
        return h
    if len(p)<3: raise ValueError("degenerate land polygon")
    h=half(p)[:-1]+half(p[::-1])[:-1]
    if len(h)<3: raise ValueError("degenerate land polygon")
    return tuple(h)


def rect(lo,hi):
    if lo[0]>=hi[0] or lo[1]>=hi[1]: raise ValueError("inverted land rectangle")
    return ((lo[0],lo[1]),(hi[0],lo[1]),(hi[0],hi[1]),(lo[0],hi[1]))


def yaw_pt(p,o,yaw):
    c,s=math.cos(yaw),math.sin(yaw)
    # Snap exactly cardinal transforms, without moving genuinely off-axis requests.
    if yaw in (0,math.pi/2,-math.pi/2,math.pi,-math.pi):
        c,s={0:(1,0),math.pi/2:(0,1),-math.pi/2:(0,-1),math.pi:(-1,0),-math.pi:(-1,0)}[yaw]
    return (o[0]+c*p[0]+s*p[1],o[1]-s*p[0]+c*p[1])


def obb(lo,hi,o,yaw):
    return hull(yaw_pt(p,o,yaw) for p in rect(lo,hi))


def bounds(p,r=0.):
    return (min(x for x,z in p)-r,min(z for x,z in p)-r,max(x for x,z in p)+r,max(z for x,z in p)+r)


def pt_seg(p,a,b):
    d=sub(b,a)
    dd=d[0]*d[0]+d[1]*d[1]
    if dd==0: return math.dist(p,a)
    e=sub(p,a)
    t=min(1.,max(0.,(d[0]*e[0]+d[1]*e[1])/dd))
    return math.hypot(e[0]-t*d[0],e[1]-t*d[1])


def dist_seg(a,b,c,d):
    if max(min(a[0],b[0]),min(c[0],d[0]))<=min(max(a[0],b[0]),max(c[0],d[0])) and max(min(a[1],b[1]),min(c[1],d[1]))<=min(max(a[1],b[1]),max(c[1],d[1])):
        q,r,s,t=cross(a,b,c),cross(a,b,d),cross(c,d,a),cross(c,d,b)
        if min(q,r)<=EPS and max(q,r)>=-EPS and min(s,t)<=EPS and max(s,t)>=-EPS: return 0.
    return min(pt_seg(a,c,d),pt_seg(b,c,d),pt_seg(c,a,b),pt_seg(d,a,b))


def inside(x,p):
    return all(cross(a,b,x)>=-EPS for a,b in edges(p))


def polygon_distance(p,q):
    if not p or not q: raise ValueError("empty shape")
    if inside(p[0],q) or inside(q[0],p): return 0.
    return min(dist_seg(a,b,c,d) for a,b in edges(p) for c,d in edges(q))


def polygon_capsule(p,a,b):
    if inside(a,p) or inside(b,p): return 0.
    return min(dist_seg(a,b,c,d) for c,d in edges(p))


def separation(a,b):
    p,q=a["xz"],b["xz"]
    r,s=a.get("radius",0.),b.get("radius",0.)
    if len(p)==2:
        d=dist_seg(*p,*q) if len(q)==2 else polygon_capsule(q,*p)
    else:
        d=polygon_capsule(p,*q) if len(q)==2 else polygon_distance(p,q)
    return d-r-s


def clip_area(subject, cutter):
    """Area of intersection of CCW convex polygons; translate first for precision."""
    o=subject[0]
    h=[sub(x,o) for x in subject]
    c=tuple(sub(x,o) for x in cutter)
    for a,b in edges(c):
        old,h=h,[]
        if not old: break
        for p,q in edges(old):
            cp,cq=cross(a,b,p),cross(a,b,q)
            if (cp>=0)!=(cq>=0):
                t=cp/(cp-cq)
                h.append((p[0]+t*(q[0]-p[0]),p[1]+t*(q[1]-p[1])))
            if cq>=0: h.append(q)
    return 0. if len(h)<3 else abs(math.fsum(a[0]*b[1]-a[1]*b[0] for a,b in edges(h)))*.5


def prism_points(lo,hi):
    if any(a>=b for a,b in zip(lo,hi)): raise ValueError("inverted 3D box")
    return itertools.product(*zip(lo,hi))


def pitched_frame(origin,direction):
    # RuralBridge Basis(right, forward.cross(right), forward).
    def normal(p):
        n=math.sqrt(sum(v*v for v in p))
        if n<EPS: raise ValueError("degenerate bridge frame")
        return tuple(v/n for v in p)
    f=normal(direction)
    r=normal((f[2],0,-f[0]))
    u=(f[1]*r[2],f[2]*r[0]-f[0]*r[2],-f[1]*r[0])
    return lambda p: tuple(origin[i]+r[i]*p[0]+u[i]*p[1]+f[i]*p[2] for i in range(3))
