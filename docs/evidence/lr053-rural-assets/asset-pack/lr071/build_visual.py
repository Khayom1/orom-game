
"""Rebuild the three original LR-071 reference assets. Python 3 + NumPy/Pillow."""
import argparse
import io
import json
import math as m
from pathlib import Path
import random
import struct

import numpy as np
from PIL import Image

# First row: leaf, pale midrib, waxy stalk, husk. Second row: stone, clay,
# red slip, tassel. All RGB values are sRGB, sampled linearly for vertex colors.
SWATCHES = [(101, 121, 69), (129, 146, 83), (114, 131, 73), (164, 153, 97),
            (140, 135, 117), (173, 116, 84), (145, 82, 56), (163, 131, 73)]
DIM = 32

def srgb(x):
    v = np.asarray(x) / 255
    return np.where(v <= .04045, v / 12.92, ((v + .055) / 1.055)**2.4)

def atlas():
    image = Image.new("RGB", (DIM*4, DIM*2))
    rng = random.Random(4071)
    for i, c in enumerate(SWATCHES):
        for y in range(DIM):
            for x in range(DIM):
                xx, yy = x / DIM, y / DIM
                grain = rng.uniform(-5, 5)
                if i < 4:
                    grain += (3.8*m.cos(m.tau*xx*5+.4*m.sin(m.tau*yy)) +
                              3.4*m.sin(m.tau*(xx+yy*.4)))
                elif i == 4:
                    grain += (4.8*m.cos(m.tau*(yy*4+.11*m.sin(m.tau*xx))) +
                              4*m.sin(m.tau*(xx+yy)))
                elif i in (5, 6):
                    grain += (3.1*m.cos(m.tau*(yy*6+.06*m.sin(m.tau*xx))) +
                              3*m.sin(m.tau*xx))
                    if rng.random() < .022:
                        grain -= 13
                else:
                    grain += 4*m.cos(m.tau*xx*4)
                image.putpixel((i%4*DIM+x, i//4*DIM+y),
                               tuple(max(0, min(255, round(v+grain))) for v in c))
    b = io.BytesIO()
    image.save(b, "PNG", optimize=True)
    return b.getvalue()

def unit(v):
    return v / np.linalg.norm(v)

class Mesh:
    def __init__(self, near, sheet):
        self.near = near
        self.sheet = sheet
        self.double_sided = False
        self.vert = []
        self.idx = []
        self.seen = {}

    def tri(self, pts, tex, i, tone=1, ns=None):
        a, b, c = np.array(pts)
        n = np.cross(b-a, c-a)
        if np.dot(n, n) < 1e-16:
            raise ValueError("degenerate triangle")
        n = unit(n)
        uv = [((i%4*DIM+1.5+u*(DIM-3))/128,
               (i//4*DIM+1.5+v*(DIM-3))/64) for u,v in tex]
        color = (min(1.,float(tone)),)*3 if self.near else tuple(srgb(SWATCHES[i])*tone)
        for j, p in enumerate(pts):
            row = tuple(map(float, p)) + tuple(n if ns is None else ns[j]) + color
            key = tuple(round(v, 7) for v in (row + uv[j] if self.near else row))
            if key not in self.seen:
                self.seen[key] = len(self.vert)
                self.vert.append(key)
            self.idx.append(self.seen[key])

    def quad(self, a,b,c,d, uv, i, tone=1, ns=None):
        if ns is None:
            self.tri((a,b,c), uv[:3], i, tone)
            self.tri((a,c,d), (uv[0],uv[2],uv[3]), i, tone)
        else:
            self.tri((a,b,c), uv[:3], i, tone, ns[:3])
            self.tri((a,c,d), (uv[0],uv[2],uv[3]), i, tone, (ns[0],ns[2],ns[3]))

    def tube(self, points, radii, sides, tile, *, stretch=1., angle=0., shade=1.):
        path = np.array(points)
        axis = unit(path[-1]-path[0])
        t = unit(np.cross(axis, [0,1,0] if abs(axis[1]) < .9 else [0,0,1]))
        s = np.cross(axis, t)
        ring = []
        for i,(p,r) in enumerate(zip(path,radii)):
            tan = unit(path[min(len(path)-1,i+1)]-path[max(0,i-1)])
            t = unit(t-np.dot(t,tan)*tan)
            s = np.cross(tan,t)
            points=[p+r*(m.cos(angle+m.tau*j/sides)*t+
                         stretch*m.sin(angle+m.tau*j/sides)*s)
                    for j in range(sides)]
            if i==0 and p[1]==0:
                for point in points:
                    point[1]=0
            ring.append(points)
        for i in range(len(path)-1):
            v,w = i/(len(path)-1), (i+1)/(len(path)-1)
            for j in range(sides):
                k=(j+1)%sides
                u,h=j/sides,(j+1)/sides
                self.quad(ring[i][j],ring[i][k],ring[i+1][k],ring[i+1][j],
                          ((u,v),(h,v),(h,w),(u,w)),tile,shade)
        for j in range(sides):
            k=(j+1)%sides
            self.tri((path[0],ring[0][k],ring[0][j]),((.5,.5),(0,0),(1,0)),tile,shade)
            self.tri((path[-1],ring[-1][j],ring[-1][k]),((.5,.5),(0,0),(1,0)),tile,shade)

    def glb(self):
        buf = bytearray()
        views, acc = [], []
        def view(data, target=None):
            while len(buf)%4:
                buf.append(0)
            rec={"buffer":0,"byteOffset":len(buf),"byteLength":len(data)}
            if target is not None:
                rec["target"]=target
            views.append(rec)
            buf.extend(data)
            return len(views)-1
        def accessor(a, t, ct, target, limits=False, normalized=False):
            v = {"bufferView":view(a.tobytes(),target),"componentType":ct,
                 "type":t,"count":len(a)}
            if limits:
                v.update(min=a.min(axis=0).tolist(),max=a.max(axis=0).tolist())
            if normalized:
                v["normalized"]=True
            acc.append(v)
            return len(acc)-1
        verts = np.asarray(self.vert, dtype="<f4")
        attrs = {name:accessor(verts[:,col], "VEC3", 5126, 34962, name=="POSITION")
                 for name,col in [("POSITION",slice(0,3)),("NORMAL",slice(3,6)),
                                   ]}
        rgba=np.column_stack((np.rint(verts[:,6:9]*255).astype("u1"),
                              np.full(len(verts),255,dtype="u1")))
        attrs["COLOR_0"]=accessor(rgba,"VEC4",5121,34962,normalized=True)
        if self.near:
            uv=np.rint(verts[:,9:11]*65535).astype("<u2")
            attrs["TEXCOORD_0"] = accessor(uv,"VEC2",5123,34962,normalized=True)
        ix = accessor(np.asarray(self.idx,dtype="<u2"),"SCALAR",5123,34963)
        mat={"name":"Panj study matte atlas" if self.near else "Panj study matte vertex",
             "doubleSided":self.double_sided,"pbrMetallicRoughness":
                 {"metallicFactor":0,"roughnessFactor":.94}}
        spec={"asset":{"version":"2.0","generator":"OROM original LR-071 study"},
              "scene":0,"scenes":[{"nodes":[0]}],"nodes":[{"mesh":0}],
              "meshes":[{"primitives":[{"attributes":attrs,"indices":ix,"material":0}]}],
              "materials":[mat],"accessors":acc,"bufferViews":views}
        if self.near:
            mat["pbrMetallicRoughness"]["baseColorTexture"]={"index":0}
            spec.update(images=[{"mimeType":"image/png","bufferView":view(self.sheet)}],
                        textures=[{"sampler":0,"source":0}],
                        samplers=[{"magFilter":9729,"minFilter":9729,"wrapS":33071,"wrapT":33071}])
        while len(buf)%4:
            buf.append(0)
        spec["buffers"]=[{"byteLength":len(buf)}]
        data=json.dumps(spec,separators=(",",":")).encode()
        data+=b" "*((-len(data))%4)
        return struct.pack("<4sII",b"glTF",2,28+len(data)+len(buf))+struct.pack(
            "<I4s",len(data),b"JSON")+data+struct.pack("<I4s",len(buf),b"BIN\0")+buf

def maize(g):
    g.double_sided=True
    g.tube([(0,0,0),(.011,.62,.025),(.054,1.32,.031),(.075,1.79,.045)],
           [.025,.021,.016,.010], 7 if g.near else 3,2)
    # Alternating points of insertion on a leaning stalk. Blade width peaks near
    # the sheath and narrows into a twisting tip instead of mirroring opposite sides.
    leaves = [(0.22,211,.44,.105,.09),(0.36,23,.58,.122,.05),
              (.59,157,.63,.131,.10),(.74,325,.62,.135,.08),
              (.91,207,.61,.127,.11),(1.08,32,.55,.118,.13),
              (1.26,161,.49,.110,.14),(1.44,344,.38,.097,.18)]
    for y,az,length,width,up in leaves:
        a=m.radians(az)
        out=np.array([m.cos(a),0,m.sin(a)])
        side=np.array([-m.sin(a),0,m.cos(a)])
        root=np.array([y*.043,y,.001+y*.024])
        n=6
        rows=[]
        rownorm=[]
        for j in range(n):
            t=j/n
            mid=root+length*t*out+np.array([0,up*t+.22*m.sin(m.pi*t)-.255*t**2,0])
            wide=.5*width*(.13+.99*m.sin(m.pi*t**.58))
            twist=(.48*t+.2)*(-1 if az>140 else 1)
            s=side*m.cos(twist)+np.array([0,m.sin(twist),0])
            rows.append([mid-wide*s,mid+np.array([0,.013*m.sin(m.pi*t),0]),mid+wide*s])
            tangent=length*out+np.array([0,up+.22*m.pi*m.cos(m.pi*t)-.51*t,0])
            rownorm.append(unit(np.cross(s,tangent)))
        for j in range(n-1):
            t,v=j/n,(j+1)/n
            l,b,r=rows[j]
            L,B,R=rows[j+1]
            normals=(rownorm[j],rownorm[j],rownorm[j+1],rownorm[j+1])
            if g.near:
                g.quad(l,b,B,L,((0,t),(.5,t),(.5,v),(0,v)),0,.88,normals)
                g.quad(b,r,R,B,((.5,t),(1,t),(1,v),(.5,v)),0,1.,normals)
            else:
                g.quad(l,r,R,L,((0,t),(1,t),(1,v),(0,v)),0,.94,normals)
        l,b,r=rows[-1]
        tip=root+length*out+np.array([0,up-.255,0])
        if g.near:
            u=(n-1)/n
            g.tri((l,b,tip),((0,u),(.5,u),(.5,1)),1,.9)
            g.tri((b,r,tip),((.5,u),(1,u),(.5,1)),1,.9)
        else:
            g.tri((l,r,tip),((0,.8),(1,.8),(.5,1)),1,.9)
    # Opaque husk and a small curved silk tip. Not exposed kernels.
    g.tube([(.03,.87,.025),(.089,.959,.019),(.139,1.092,.016),(.156,1.162,.016)],
           [.008,.035,.036,.008],8 if g.near else 4,3, stretch=.88)
    if g.near:
        g.tube([(.156,1.162,.016),(.173,1.185,.015),(.188,1.181,.022)],
               [.008,.006,.002],4,7)
    g.tube([(.075,1.73,.045),(.08,1.91,.047),(.092,1.997,.047)],
           [.010,.007,.0025],5 if g.near else 3,7)
    for j in range(6):
        a=j*2.40
        y=1.775+.018*j
        r=.10+.014*(j%3)
        dx,dz=r*m.cos(a),r*m.sin(a)
        path=[(.077,y,.045),(.077+dx*.64,y+.060,.045+dz*.64),
              (.077+dx,y+.108,.045+dz)]
        if g.near:
            g.tube(path,[.005,.005,.002],4,7)
        else:
            start,_,end=np.asarray(path)
            across=unit(np.cross(end-start,[0,1,0]))*.005
            g.tri((start-across,start+across,end),((0,0),(1,0),(.5,1)),7)
            across=unit(np.cross(end-start,across))*.005
            g.tri((start-across,start+across,end),((0,0),(1,0),(.5,1)),7)

def verge(g):
    # Stagger the crowns at two depths and break the ruler-straight former line.
    stones=[(-.63,.096,.23,.158,.20,-.40),(-.39,-.089,.25,.287,.24,.30),
            (-.04,.067,.32,.50,.27,-.18),(.30,-.022,.23,.315,.265,.21),
            (.625,.084,.18,.19,.15,-.30),(.74,-.105,.141,.118,.124,.61)]
    for i,(x,z,rx,h,rz,turn) in enumerate(stones):
        count=10 if g.near else 6
        phases=[m.tau*j/count for j in range(count)]
        rad=[.94+.07*m.sin(3*a+1.24*i)+.04*m.cos(5*a+.57*i) for a in phases]
        lifts=[.052*m.sin(2*a+.34*i)+.032*m.cos(3*a+i) for a in phases]
        strata=[(.97,0.),(1.,.29),(.94,.64),(.67,.93)] if g.near else [
                (.96,0.),(1.,.38),(.73,.89)]
        rings=[]
        for s,(p,y) in enumerate(strata):
            new=[]
            for j,a in enumerate(phases):
                u=rx*p*rad[j]*m.cos(a)
                v=rz*p*rad[j]*m.sin(a)
                new.append([x+u*m.cos(turn)-v*m.sin(turn)+y*h*.18,
                            max(0,h*(y+(lifts[j] if s else 0))),
                            z+u*m.sin(turn)+v*m.cos(turn)-y*h*.11])
            rings.append(new)
        shade=.86+(i%4)*.04
        for k in range(len(rings)-1):
            v=k/len(rings)
            w=(k+1)/len(rings)
            for j in range(count):
                j1=(j+1)%count
                a,b=j/count,(j+1)/count
                g.quad(rings[k][j1],rings[k][j],rings[k+1][j],rings[k+1][j1],
                       ((b,v),(a,v),(a,w),(b,w)),4,shade+.035*k)
        crest=[x+.16*h,h,z-.10*h]
        for j in range(count):
            k=(j+1)%count
            g.tri((rings[-1][k],rings[-1][j],crest),((0,.8),(1,.8),(.5,1)),4,shade+.09)
            g.tri((rings[0][j],rings[0][k],(x,0,z)),((0,0),(1,0),(.5,.5)),4,shade*.8)

def jar(g):
    # Body and inner wall are one continuous pair of rings, meeting at the rim.
    # A shallow underside is closed; the upper opening is actual geometry.
    outer=[(.087,.0),(.107,.015),(.128,.066),(.158,.136),(.166,.199),
           (.151,.267),(.124,.300),(.087,.331),(.069,.353),(.073,.390),(.079,.408),
           (.074,.421)]
    inner=[(.061,.420),(.057,.397),(.057,.351),(.077,.318),(.113,.282),
           (.132,.211),(.123,.121),(.077,.049)]
    if not g.near:
        outer=[outer[i] for i in (0,2,4,5,7,8,10,11)]
        inner=[inner[i] for i in (0,2,4,6,7)]
    profile=outer+inner
    n=28 if g.near else 14
    rings=[]; normals=[]
    for k,(r,y) in enumerate(profile):
        pr,py=profile[max(0,k-1)]
        nr,ny=profile[min(k+1,len(profile)-1)]
        rr=[]; ng=[]
        for j in range(n):
            a=m.tau*j/n
            wobble=1+.027*m.cos(3*a+.7*y)+.016*m.sin(5*a-y)
            rr.append([r*wobble*m.cos(a)+y*.025,y, .98*r*wobble*m.sin(a)])
            ng.append(unit(np.asarray([(ny-py)*m.cos(a),pr-nr,(ny-py)*m.sin(a)/.98])))
        rings.append(rr)
        normals.append(ng)
    for k in range(len(profile)-1):
        v=min(1,profile[k][1]/.421)
        w=min(1,profile[k+1][1]/.421)
        mid=(v+w)/2
        tile=6 if (k>=len(outer)-2 or .64<mid<.81) else 5
        shade=.83 if k>=len(outer) else .98
        for j in range(n):
            j1=(j+1)%n
            a,b=j/n,(j+1)/n
            g.quad(rings[k][j1],rings[k][j],rings[k+1][j],rings[k+1][j1],
                   ((b,v),(a,v),(a,w),(b,w)),tile,shade,
                   (normals[k][j1],normals[k][j],normals[k+1][j],normals[k+1][j1]))
    for j in range(n):
        k=(j+1)%n
        g.tri((rings[0][j],rings[0][k],(0,0,0)),((0,0),(1,0),(.5,.5)),5)
        g.tri((rings[-1][k],rings[-1][j],(.001,.047,0)),((0,0),(1,0),(.5,.5)),6,.77)
    handle=[(.091,.342,0),(.151,.337,0),(.197,.302,.005),
            (.205,.256,.007),(.195,.216,.006),(.164,.194,.002)]
    if not g.near:
        handle=[handle[i] for i in (0,1,3,4,5)]
    g.tube(handle,[.016]*len(handle),8 if g.near else 5,5,stretch=.86)

BUILD={"maize_archleaf":maize,"verge_alluvium":verge,"jar_redslip":jar}

def generate(out):
    out.mkdir(parents=True,exist_ok=True)
    image=atlas()
    (out/"panj_study_atlas.png").write_bytes(image)
    for name, fn in BUILD.items():
        for tier in ("near","far"):
            g=Mesh(tier=="near",image)
            fn(g)
            (out/f"{name}_{tier}.glb").write_bytes(g.glb())

if __name__ == "__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("out",type=Path)
    generate(p.parse_args().out)

