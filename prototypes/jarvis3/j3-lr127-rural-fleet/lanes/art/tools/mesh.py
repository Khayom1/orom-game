"""Small original-art glTF exporter: one indexed mesh, opaque vertex colors and optional glass."""
import base64, json, math, struct

def srgb(v): return v/12.92 if v<=.04045 else ((v+.055)/1.055)**2.4
def rgba(h,alpha=1.):
    return tuple(srgb(int(h.lstrip("#")[i:i+2],16)/255.) for i in (0,2,4))+(alpha,)
def add(a,b): return tuple(x+y for x,y in zip(a,b))
def sub(a,b): return tuple(x-y for x,y in zip(a,b))
def scale(a,k): return tuple(x*k for x in a)
def dot(a,b): return sum(x*y for x,y in zip(a,b))
def cross(a,b): return (a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0])
def norm(a): return math.sqrt(dot(a,a))
def unit(a):
    n=norm(a)
    if n<=1e-10: raise ValueError("zero normal")
    return scale(a,1/n)
def lerp(a,b,t): return a+(b-a)*t
def vecmix(a,b,t): return tuple(lerp(x,y,t) for x,y in zip(a,b))

class Part:
    def __init__(self):
        self.pos=[]; self.norm=[]; self.color=[]; self.ind=[]; self.seen={}
    def add(self,p,n,c):
        x=tuple(round(v,7) for v in (*p,*n,*c))
        if x not in self.seen:
            self.seen[x]=len(self.pos)
            self.pos.append(x[:3]);self.norm.append(x[3:6]);self.color.append(x[6:])
        return self.seen[x]
    def tri(self,a,b,c,tint,normal=None, smooth=None):
        cr=cross(sub(b,a),sub(c,a))
        if norm(cr)<1e-10: return
        n=unit(cr)
        rev=normal is not None and dot(n,normal)<0.
        if rev:
            b,c=c,b;n=scale(n,-1.)
            if smooth: smooth=(smooth[0],smooth[2],smooth[1])
        vals=(a,b,c)
        self.ind.extend(self.add(p,smooth[i] if smooth else n,tint) for i,p in enumerate(vals))
    def quad(self,a,b,c,d,tint,normal=None):
        self.tri(a,b,c,tint,normal);self.tri(a,c,d,tint,normal)
    def poly(self,pts,tint,normal=None):
        for j in range(1,len(pts)-1): self.tri(pts[0],pts[j],pts[j+1],tint,normal)
    def box(self,c,d,tint,lean=0.):
        # Rectilinear baked props. Lean changes upper face Z (seat backs).
        x,y,z=c;hx,hy,hz=(t*.5 for t in d)
        a=[(x+i*hx,y+j*hy,z+k*hz+(lean if j>0 else 0.)) for i,j,k in
           [(-1,-1,-1),(1,-1,-1),(1,-1,1),(-1,-1,1),(-1,1,-1),(1,1,-1),(1,1,1),(-1,1,1)]]
        for ids,n in [((0,1,2,3),(0,-1,0)),((4,7,6,5),(0,1,0)),((0,4,5,1),(0,0,-1)),
                      ((3,2,6,7),(0,0,1)),((0,3,7,4),(-1,0,0)),((1,5,6,2),(1,0,0))]:
            self.quad(*(a[i] for i in ids),tint,n)
    def oval(self,c,rx,ry,n,tint,faced=-1):
        a=[(c[0]+rx*math.cos(j*math.tau/n),c[1]+ry*math.sin(j*math.tau/n),c[2]) for j in range(n)]
        for j in range(n): self.tri(c,a[j],a[(j+1)%n],tint,(0,0,faced))

def material(name):
    out=dict(name=name,pbrMetallicRoughness=dict(baseColorFactor=[1,1,1,1],metallicFactor=0.,roughnessFactor=.72))
    if name=="Paint":
        out["pbrMetallicRoughness"].update(metallicFactor=.03,roughnessFactor=.57)
    if name=="Glass":
        out.update(alphaMode="BLEND",doubleSided=True)
        out["pbrMetallicRoughness"]["roughnessFactor"]=.32
    return out

def write_gltf(dst,id_,parts,paint=None):
    blob=bytearray(); access=[]; views=[]; prim=[]
    def arr(rows,n,component,target):
        while len(blob)%4: blob.append(0)
        start=len(blob)
        flat=rows if n==1 else [x for row in rows for x in row]
        f="f" if component==5126 else "H"
        blob.extend(struct.pack("<"+f*len(flat),*flat))
        views.append(dict(buffer=0,byteOffset=start,byteLength=len(blob)-start,target=target))
        a=dict(bufferView=len(views)-1,componentType=component,count=len(rows),type="SCALAR" if n==1 else "VEC"+str(n))
        if n==3 and not len(access)%4:
            a.update(min=[min(x[i] for x in rows) for i in range(3)],max=[max(x[i] for x in rows) for i in range(3)])
        access.append(a)
        return len(access)-1
    mats=[]; triangle=0
    for label,part in parts.items():
        if not part.ind: continue
        attrs=dict(POSITION=arr(part.pos,3,5126,34962),NORMAL=arr(part.norm,3,5126,34962),COLOR_0=arr(part.color,4,5126,34962))
        inds=arr(part.ind,1,5123,34963)
        prim.append(dict(attributes=attrs,indices=inds,material=len(mats),mode=4))
        mat=material(label)
        if label=='Paint' and paint: mat['pbrMetallicRoughness']['baseColorFactor']=list(rgba(paint))
        mats.append(mat);triangle+=len(part.ind)//3
    if not triangle: raise ValueError("empty artifact")
    doc=dict(asset=dict(version="2.0",generator="OROM LR-127 original scoped metric artwork"),
             scene=0,scenes=[dict(nodes=[0])],nodes=[dict(name=id_,mesh=0)],meshes=[dict(name=id_,primitives=prim)],
             materials=mats,buffers=[dict(byteLength=len(blob),uri="data:application/octet-stream;base64,"+base64.b64encode(blob).decode("ascii"))],
             bufferViews=views,accessors=access)
    dst.write_bytes((json.dumps(doc,separators=(",",":"),sort_keys=True,allow_nan=False)+"\n").encode("ascii"))
    allpos=[point for p in parts.values() for point in p.pos]
    bounds=[[round(f(x[i] for x in allpos),6) for i in range(3)] for f in (min,max)]
    return {"triangles":triangle,"surfaces":len(mats),"bounds_m":bounds}
