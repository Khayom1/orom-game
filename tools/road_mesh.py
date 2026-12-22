"""Joinable two-lane road ribbons, local meters, no external dependencies.

A road width or pavement here is caller metadata, never a survey made by this module.
Geographic points are WGS84 (lon, lat, elevation_m) and share an explicit local
origin and vertical datum. Projected points are easting, northing, elevation_m.
"""
from dataclasses import asdict, dataclass
from math import cos, hypot, isfinite, radians, sin, sqrt

SURFACES = {"asphalt", "concrete", "paved-unspecified", "unknown"}
SOURCES = {"source-reported", "design-assumption", "unknown"}
EPS = 1e-8


@dataclass(frozen=True)
class RoadSpec:
    id: str
    paved_width_m: float
    width_basis: str
    surface: str
    surface_basis: str
    lane_basis: str
    source_ref: str
    elevation_datum: str
    lane_count: int = 2

    def validate(self):
        if self.lane_count != 2 or not isfinite(self.paved_width_m) or not 3.0 <= self.paved_width_m <= 15.0:
            raise ValueError("two-lane ribbon needs an explicit paved_width_m in [3, 15]")
        if not self.id.strip() or not self.source_ref.strip() or not self.elevation_datum.strip():
            raise ValueError("road ID, data reference and vertical datum are required")
        if self.surface not in SURFACES or not all(k in SOURCES for k in (self.width_basis,self.surface_basis,self.lane_basis)):
            raise ValueError("invalid metadata surface/basis")
        if (self.surface == "unknown") != (self.surface_basis == "unknown"):
            raise ValueError("unknown surfacing must remain unknown")
        if self.width_basis == "unknown":
            raise ValueError("geometry width must be reported or explicitly a design assumption")


@dataclass
class RoadMesh:
    vertices: list
    triangles: list
    uvs_m: list
    centerline_m: list
    metadata: dict


def _ecef_horizontal(lon, lat):
    lon, lat = radians(lon), radians(lat)
    a = 6378137.0
    e2 = 6.6943799901413165e-3
    n = a / sqrt(1.0 - e2 * sin(lat)**2)
    return (n * cos(lat) * cos(lon), n * cos(lat) * sin(lon), n * (1-e2) * sin(lat))


def local_points(points, frame, origin=None):
    """XYZ in Blender convention (+X east, +Y north, +Z up), using a common origin.

    Geographic XY uses WGS84 ellipsoidal horizontal ENU on a local plane, Z
    keeps the declared elevation datum; do not treat source heights as pavement
    survey or mix different vertical datums. Radius capped at 40 km.
    """
    if frame not in {"projected-m", "wgs84-lonlat"}:
        raise ValueError("frame must be projected-m or wgs84-lonlat")
    if frame == "wgs84-lonlat" and origin is None:
        raise ValueError("all geographic roads need one explicit shared origin")
    base = tuple(origin) if origin is not None else (0.,0.,0.)
    sequence = [tuple(map(float,row)) for row in points]
    if any(len(p)!=3 or not all(isfinite(t) for t in p) for p in [base,*sequence]):
        raise ValueError("all points and origin must be finite XYZ triples")
    if frame == "projected-m":
        return [tuple(v-o for v,o in zip(p,base)) for p in sequence]
    lon0,lat0,z0 = base
    if any(abs(p[0])>180 or abs(p[1])>=90 for p in [base,*sequence]):
        raise ValueError("invalid WGS84 longitude/latitude")
    sx,sy,sz = _ecef_horizontal(lon0,lat0)
    a,b = radians(lon0),radians(lat0)
    output=[]
    for lon,lat,z in sequence:
        x,y,h = _ecef_horizontal(lon,lat)
        x,y,h = x-sx,y-sy,h-sz
        east = -sin(a)*x+cos(a)*y
        north = -sin(b)*cos(a)*x-sin(b)*sin(a)*y+cos(b)*h
        if hypot(east,north)>40000 or hypot(x,y,h)>40000:
            raise ValueError("point is outside the supported local tangent plane extent")
        output.append((east,north,z-z0))
    return output


def _sub(a,b): return a[0]-b[0],a[1]-b[1]
def _dot(a,b): return a[0]*b[0]+a[1]*b[1]
def _cross(a,b): return a[0]*b[1]-a[1]*b[0]
def _perp(a): return -a[1],a[0]
def _add(a,b): return a[0]+b[0],a[1]+b[1]
def _mul(a,b): return a[0]*b,a[1]*b


def _signed(a,b,c): return _cross(_sub(b,a),_sub(c,a))


def _intersect(a,b,c,d):
    f,g,h,i = _signed(a,b,c),_signed(a,b,d),_signed(c,d,a),_signed(c,d,b)
    if (f>EPS and g<-EPS or f<-EPS and g>EPS) and (h>EPS and i<-EPS or h<-EPS and i>EPS):
        return True
    for k,p,u,v in ((f,c,a,b),(g,d,a,b),(h,a,c,d),(i,b,c,d)):
        if abs(k)<=EPS and all(min(u[j],v[j])-EPS<=p[j]<=max(u[j],v[j])+EPS for j in (0,1)):
            return True
    return False


def _simple_boundary(boundary):
    n=len(boundary)
    segments=[]
    for k in range(n):
        a,b=boundary[k],boundary[(k+1)%n]
        segments.append((min(a[0],b[0]),max(a[0],b[0]),min(a[1],b[1]),max(a[1],b[1]),k,a,b))
    active=[]
    for left,right,low,high,j,c,d in sorted(segments):
        active=[s for s in active if s[1]>=left-EPS]
        for _,_,sy0,sy1,i,a,b in active:
            if (i-j)%n in (0,1,n-1) or sy0>high+EPS or sy1<low-EPS:
                continue
            if _intersect(a,b,c,d):
                raise ValueError("pavement boundaries touch or cross; split/refine this centerline")
        active.append((left,right,low,high,j,c,d))


def build(points, spec: RoadSpec, *, frame="projected-m", origin=None, miter_limit=2.5):
    spec.validate()
    if not isfinite(miter_limit) or not 1.0 <= miter_limit <= 5.0:
        raise ValueError("miter_limit must be between 1 and 5")
    pts=[]
    dropped=0
    for p in local_points(points,frame,origin):
        if not pts or hypot(*_sub(p,pts[-1]))>=1.e-5:
            pts.append(p)
        elif abs(p[2]-pts[-1][2])>1.e-4:
            raise ValueError("vertical discontinuity at duplicate centerline point")
        else:
            dropped+=1
    if len(pts)<2:
        raise ValueError("at least two distinct centerline points are required")
    ds=[hypot(*_sub(b,a)) for a,b in zip(pts,pts[1:])]
    tangent=[_mul(_sub(b,a),1/s) for a,b,s in zip(pts,pts[1:],ds)]
    width=spec.paved_width_m
    half=.5*width
    chain=[0.]
    for d in ds:chain.append(chain[-1]+d)
    verts=[];uv=[]
    def make(i,dx,side):
        x,y,z=pts[i]
        verts.append((x+dx[0],y+dx[1],z))
        uv.append((0.0 if side==1 else width,chain[i]))
        return len(verts)-1

    joins=[]
    for i in range(len(pts)):
        if i in (0,len(pts)-1):
            d=_perp(tangent[0] if i==0 else tangent[-1])
            left,right=(make(i,_mul(d,side*half),side) for side in (1,-1))
            joins.append((left,right,left,right))
            continue
        left,right=tangent[i-1],tangent[i]
        turn=_cross(left,right)
        p,q=_perp(left),_perp(right)
        dot=_dot(left,right)
        if 1+dot<1.e-4:
            raise ValueError("U-turn is too tight for a two-lane strip; author a centerline arc")
        miter=_mul(_add(p,q),half/(1+dot))
        ratio=hypot(*miter)/half
        if ratio>6.0:
            raise ValueError("U-turn corner too sharp; add points along the actual curve")
        if ratio<=miter_limit+EPS or abs(turn)<EPS:
            li,ri = (make(i,_mul(miter,side),side) for side in (1,-1))
            joins.append((li,ri,li,ri))
        elif turn>0:
            li=make(i,miter,1);ri=make(i,_mul(p,-half),-1);ro=make(i,_mul(q,-half),-1)
            joins.append((li,ri,li,ro))
        else:
            ri=make(i,_mul(miter,-1),-1);li=make(i,_mul(p,half),1);lo=make(i,_mul(q,half),1)
            joins.append((li,ri,lo,ri))
    # Validate the actual outline; reject geometry that would overlap rather than
    # silently filling a junction, collapsing a curve, or inventing a road deck.
    l=[];r=[]
    for li,ri,lo,ro in joins:
        l.append(li);r.append(ri)
        if li!=lo:l.append(lo)
        if ri!=ro:r.append(ro)
    boundary=l+r[::-1]
    _simple_boundary([verts[k] for k in boundary])
    faces=[]
    def face(a,b,c):
        s=_signed(verts[a],verts[b],verts[c])
        if s<=EPS:
            raise ValueError("folded or zero-area road span; refine densely spaced or tight turns")
        faces.append((a,b,c))
    bevels=0
    for j,((li,ri,lo,ro),(nl,nr,_,_)) in enumerate(zip(joins,joins[1:])):
        face(ro,nr,nl);face(ro,nl,lo)
        if lo!=li:
            face(ri,lo,li);bevels+=1
        if ro!=ri:
            face(li,ri,ro);bevels+=1
    info=asdict(spec)
    info.update({"input_frame":frame,"input_origin":origin,"axis":"X east, Y north, Z up","units":"meters",
                 "len_xy_m":chain[-1],"joint_rule":"miter/bevel with end cuts perpendicular to supplied centerline",
                 "nominal_lane_width_m":width/2.0,
                 "end_caps":"flat, centered across endpoint; render surface has no thickness",
                 "bevel_count":bevels,"collapsed_duplicate_samples":dropped,
                 "claim":"ribbon from supplied centerline and explicit widths only; no claims of field-surveyed pavement, grades or markings"})
    return RoadMesh(verts,faces,uv,pts,info)
