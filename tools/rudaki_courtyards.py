"""Original Panj exterior yard-craft along one named design street slice (Blender 4.x).

Map shapes are used only to find actual neighboring houses, turn directions and clearance.
No true property lines, area occupancies, landmark replicas, plants, or building interiors.
"""
import argparse, hashlib, json, math, random, sys, array
from pathlib import Path
from math import sin, cos, pi, ceil, hypot
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree
SRC=Path(__file__).resolve().parent
sys.path.insert(0,str(SRC))
from street_plan import (A,B,U,N,L,WALK_OUTER,POLES,TREES,DRAINS,POLE_OFFSET,TREE_OFFSET,
                         DRAIN_OFFSET,position,station_and_offset)
P=argparse.ArgumentParser(description=__doc__)
P.add_argument('stage',type=Path)
P.add_argument('out',type=Path)
args=P.parse_args(sys.argv[sys.argv.index('--')+1:])
args.out.mkdir(parents=True,exist_ok=True)
data=json.loads(args.stage.read_text())
source=Path(bpy.data.filepath)
if not source.is_file():raise RuntimeError('Open the existing fresh Panj .blend, not an empty scene.')
if source.resolve()==(args.out/'Panj-Independent.blend').resolve():raise ValueError('Use a new output directory; preserve the source scene.')
sha=lambda p:hashlib.sha256(Path(p).read_bytes()).hexdigest()
input_sha=sha(source)
scene=bpy.context.scene
rng=random.Random(398042157)

# Deliberate original site designs, not a claim of property subdivisions. Positive / negative
# side follows the stage tangent; actual mapped anchor is independent of the proposed artwork.
plans=[
 dict(name='North limewashed forecourt',anchor=377505605,mid=54.7,side=1,depth=9.72,start=5.48,
      far=22.0,left=9.6,right=10.4,gap=3.56,wall=.79,type='lime',fin='indigo',lean=.19,drive=True),
 dict(name='Near stepped fired-brick yard',anchor=377507105,mid=27.3,side=-1,depth=8.02,start=6.74,
      far=10.67,left=4.7,right=5.8,gap=3.45,wall=1.14,type='brick',fin='oxide',lean=.10,drive=True),
 dict(name='South split-stone foot gate',anchor=377507113,mid=43.4,side=-1,depth=8.40,start=6.66,
      far=11.55,left=5.2,right=4.65,gap=1.54,wall=.91,type='stone',fin='olive',lean=-.22,drive=False),
 dict(name='South chevron steel entrance',anchor=377507159,mid=68.2,side=-1,depth=8.62,start=6.70,
      far=10.21,left=5.1,right=5.8,gap=3.42,wall=.99,type='brick',fin='olive',lean=.16,drive=True),
 dict(name='Far ochre court and step path',anchor=377507149,mid=92.3,side=-1,depth=9.82,start=6.68,
      far=19.95,left=5.1,right=5.5,gap=3.62,wall=.82,type='lime',fin='oxide',lean=-.18,drive=True),
 dict(name='Setback low stone pedestrian court',anchor=377507202,mid=106.5,side=-1,depth=10.1,start=6.61,
      far=19.6,left=4.6,right=4.5,gap=1.63,wall=.71,type='stone',fin='indigo',lean=.12,drive=False),
]

def tree_for(prefix):
    v=[];f=[]
    for obj in scene.objects:
        if obj.type!='MESH' or not obj.name.startswith(prefix):continue
        mat=obj.matrix_world;start=len(v)
        v.extend(mat@x.co for x in obj.data.vertices)
        f.extend(tuple(start+j for j in p.vertices) for p in obj.data.polygons)
    if not f:raise RuntimeError('Existing base layer required: '+str(prefix))
    return BVHTree.FromPolygons(v,f,all_triangles=False)

terrain=tree_for('Terrain_');protected=tree_for(('Roads_','Curbs_','Buildings_','Civic_'))
zcache={}
def xyz(s,d,h=0):
    x,y=position(s,d)
    key=round(s,4),round(d,4)
    if key not in zcache:
        hit=terrain.ray_cast((x,y,300),(0,0,-1),600)[0]
        if hit is None:raise RuntimeError(('Terrain not found',s,d))
        zcache[key]=hit.z
    return x,y,zcache[key]+h

def cross(a,b,c):return (b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0])
def edges(a):return list(zip(a,a[1:]+a[:1]))
def intersect(a,b,c,d):
    for i in (0,1):
        if max(a[i],b[i])+1e-8<min(c[i],d[i]) or max(c[i],d[i])+1e-8<min(a[i],b[i]):return False
    return cross(a,b,c)*cross(a,b,d)<1.e-11 and cross(c,d,a)*cross(c,d,b)<1.e-11
def inside(p,r):
    ok=False
    for a,b in edges(r):
        if (a[1]>p[1])==(b[1]>p[1]):continue
        if p[0]<(b[0]-a[0])*(p[1]-a[1])/(b[1]-a[1])+a[0]:ok=not ok
    return ok
def rect(s0,s1,d0,d1):
    return [(s0,d0),(s1,d0),(s1,d1),(s0,d1)]
rblocks=[(int(b['id']),[station_and_offset(*v[:2]) for v in b['ring']]) for b in data['buildings']]
rblocks=[(key,r) for key,r in rblocks if max(p[0] for p in r)>=19 and min(p[0] for p in r)<=134 and max(p[1] for p in r)>-28 and min(p[1] for p in r)<28]
special=[(f'pole {s}',rect(s-.47,s+.47,POLE_OFFSET-.47,POLE_OFFSET+.47)) for s in POLES]
special.extend((f'tree trunk and root collar {s}',rect(s-1.15,s+1.15,TREE_OFFSET-1.15,TREE_OFFSET+1.15)) for s in TREES)
special.extend((f'dry drainage {a}',rect(a-.10,b+.10,DRAIN_OFFSET-.35,DRAIN_OFFSET+.35)) for a,b in DRAINS)
admitted=[];blocked=[];min_walk=inf=float('inf')
ray_count=0
def guard(kind,poly):
    global min_walk,ray_count
    S,D=zip(*poly)
    sa,sb=min(S),max(S);dmin,dmax=min(D),max(D)
    if not(20<=sa and sb<=132) or dmin*dmax<0 or min(map(abs,D))<WALK_OUTER+.20:
        blocked.append((kind,'designed street/walk strip',poly));return False
    for key,r in rblocks+special:
        if not r:continue
        X,Y=zip(*r)
        if max(X)<sa or min(X)>sb or max(Y)<dmin or min(Y)>dmax:continue
        if any(inside(p,r) for p in poly) or any(inside(p,poly) for p in r) or any(intersect(a,b,c,d) for a,b in edges(r) for c,d in edges(poly)):
            blocked.append((kind,str(key),poly));return False
    # Independently sample actual integrated road, sidewalk and structures, not a stale stage plate.
    ns=max(1,ceil((sb-sa)/.36));nd=max(1,ceil((dmax-dmin)/.36))
    for i in range(ns+1):
        for j in range(nd+1):
            s=sa+(sb-sa)*i/ns;d=dmin+(dmax-dmin)*j/nd
            if not (i in (0,ns) or j in (0,nd) or inside((s,d),poly)):continue
            x,y=position(s,d)
            ray_count+=1
            if protected.ray_cast((x,y,350),(0,0,-1),700)[0] is not None:
                blocked.append((kind,'actual base occupied',(s,d)));return False
    min_walk=min(min_walk,min(map(abs,D))-WALK_OUTER)
    admitted.append({'kind':kind,'footprint_sd':poly})
    return True

PALETTE={
 'mortar':(.211,.195,.168,.94),'cap':(.415,.326,.222,.74),
 'brick1':(.323,.172,.102,.79),'brick2':(.267,.137,.089,.81),'brick3':(.393,.205,.118,.77),
 'stone1':(.276,.256,.218,.91),'stone2':(.354,.314,.255,.85),'stone3':(.232,.213,.171,.92),
 'lime1':(.468,.416,.317,.78),'lime2':(.548,.492,.386,.81),
 'indigo':(.078,.141,.189,.46),'oxide':(.228,.095,.060,.51),'olive':(.119,.168,.095,.54),
 'iron':(.075,.076,.074,.54),'hardware':(.335,.248,.133,.44),
 'mix':(.24,.225,.194,.88),'gravel':(.186,.165,.137,.96),
 'paver1':(.414,.381,.315,.82),'paver2':(.358,.321,.257,.86),'paver3':(.431,.372,.286,.81),
}
mats={}
def material(k):
    if k in mats:return mats[k]
    base=PALETTE[k];m=bpy.data.materials.new('Rudaki yard '+k);m.use_nodes=True;m.diffuse_color=(*base[:3],1.)
    nt=m.node_tree;bs=nt.nodes['Principled BSDF']
    bs.inputs['Base Color'].default_value=(*base[:3],1.);bs.inputs['Roughness'].default_value=base[3]
    if k in ('iron','olive','oxide','indigo','hardware'):bs.inputs['Metallic'].default_value=.22 if k!='hardware' else .39
    if k in ('brick1','stone1','gravel','paver1','lime1'):
        # Original compact tile, not an aerial or Google photo. Shades only: the mortar,
        # grout, bricks, bindings and metal stiles are real geometry in the exported mesh.
        W=128; pixels=array.array('f');phase=sum(map(ord,k))*.032
        for yy in range(W):
            for xx in range(W):
                u=xx/W;v=yy/W
                grain=sin((xx*61+yy*79)*1.161)*.043+sin((xx*17+yy*103)*.579)*.026
                mottles=.045*sin(2*pi*(3*u+2*v)+phase)*cos(2*pi*(5*v-2*u))+.029*sin(2*pi*(9*u+7*v))
                rgb=[min(1,max(0,(ch*(1.+grain+mottles))**(1./2.2))) for ch in base[:3]]
                pixels.extend((*rgb,1.))
        img=bpy.data.images.new('Rudaki original repeat '+k,width=W,height=W,alpha=False)
        img.pixels.foreach_set(pixels);img.pack()
        tex=nt.nodes.new('ShaderNodeTexImage');tex.image=img;tex.label='Original tile, 1.7 m repeat'
        nt.links.new(tex.outputs['Color'],bs.inputs['Base Color'])
    mats[k]=m;return m

class Batch:
    def __init__(self,name):
        self.name=name;self.v=[];self.f=[];self.m=[]
    def add(self,v,f,m):
        n=len(self.v); self.v.extend(v);self.f.extend(tuple(n+j for j in x) for x in f)
        self.m.extend([m]*len(f) if isinstance(m,str) else m)
    def solid(self,a,b,d,e,lo,hi,m,bev=.028):
        if min(b-a,e-d,hi-lo)<.012:return
        bevel=min(bev,(b-a)*.23,(e-d)*.23,(hi-lo)*.35)
        outer=[(a+bevel,d),(b-bevel,d),(b,d+bevel),(b,e-bevel),(b-bevel,e),(a+bevel,e),(a,e-bevel),(a,d+bevel)]
        vx=(a+b)*.5;vy=(d+e)*.5
        tip=[(x+(vx-x)/(b-a)*bevel,y+(vy-y)/(e-d)*bevel) for x,y in outer]
        loops=[(tip,lo),(outer,lo+bevel),(outer,hi-bevel),(tip,hi)]
        out=[xyz(x,y,z) for ring,z in loops for x,y in ring]
        faces=[tuple(reversed(range(8))),tuple(range(24,32))]
        for j in range(3):
            for i in range(8):
                q=(i+1)%8
                faces.append((j*8+i,j*8+q,(j+1)*8+q,(j+1)*8+i))
        self.add(out,faces,m)
    def veneer(self,a,b,doorward,face,lo,hi,m):
        # One relief on opaque backing, not a closed brick hidden behind the wall.
        if min(b-a,hi-lo,abs(doorward-face))<.007:return
        V=min(.012,(b-a)*.14,(hi-lo)*.14)
        base=[(a+V,lo),(b-V,lo),(b,lo+V),(b,hi-V),(b-V,hi),(a+V,hi),(a,hi-V),(a,lo+V)]
        top=[(x+((a+b)*.5-x)*.036,z+((lo+hi)*.5-z)*.085) for x,z in base]
        rows=[xyz(x,dep,z) for dep,loop in ((doorward,base),(face,top)) for x,z in loop]
        faces=[tuple(range(8,16))]
        for i in range(8):
            j=(i+1)%8
            faces.append((i,j,8+j,8+i))
        if face>doorward:faces=[tuple(reversed(f)) for f in faces]
        self.add(rows,faces,m)
    def rod(self,p,q,r,m,n=7):
        a=Vector(xyz(*p));b=Vector(xyz(*q));axis=(b-a).normalized()
        if (a-b).length<.023: return
        n0=axis.cross(Vector((0,0,1)))
        if n0.length<.001:n0=axis.cross(Vector((1,0,0)))
        n0.normalize();n1=axis.cross(n0)
        verts=[tuple(x+r*(cos(i*2*pi/n)*n0+sin(i*2*pi/n)*n1)) for x in (a,b) for i in range(n)]
        f=[(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]
        f.extend((tuple(reversed(range(n))),tuple(range(n,2*n))))
        self.add(verts,f,m)
    def finish(self,c):
        if not self.f:return None
        geo=bpy.data.meshes.new(self.name);geo.from_pydata(self.v,[],self.f);geo.update()
        if geo.validate(verbose=False):raise RuntimeError(f'Malformed geometry {self.name}')
        used=sorted(set(self.m));slots={k:i for i,k in enumerate(used)}
        for k in used:geo.materials.append(material(k))
        for p,k in zip(geo.polygons,self.m):p.material_index=slots[k]
        uv=geo.uv_layers.new(name='Original repeat in world metres')
        for q in geo.polygons:
            n=q.normal
            for i in q.loop_indices:
                X,Y,Z=geo.vertices[geo.loops[i].vertex_index].co
                uv.data[i].uv=((X if abs(n.z)>.60 else -n.y*X+n.x*Y)/1.70,(Y if abs(n.z)>.60 else Z)/1.70)
        ob=bpy.data.objects.new(self.name,geo);c.objects.link(ob)
        ob['Panj_layer']='original nonblocking frontage art (engine collision not verified)'
        ob['Survey_status']='located from mapped yards only as approximation; not legal boundary geometry'
        return ob

wall=Batch('RudakiCourts_MortaredYardScreen')
trim=Batch('RudakiCourts_SteppedStonework')
iron=Batch('RudakiCourts_CraftedOpenGate')
pave=Batch('RudakiCourts_WheelTracks_and_Pavers')
counts={'walls':0,'end_returns':0,'posts':0,'open_gate_pairs':0,'vehicle_track_approaches':0,'pedestrian_paver_approaches':0,'small_fittings':0}
summaries=[]

def build_wall(a,b,d,H,style,side):
    if b-a<.58 or not guard('perimeter wall',rect(a-.05,b+.05,d-.198,d+.198)):return False
    counts['walls']+=1
    courses=max(3,round((H-.16)/.145));rh=(H-.145)/courses
    wall.solid(a,b,d-.135,d+.135,-.06,H-.051,'mortar',.02)
    wall.solid(a-.015,b+.015,d-.166,d+.166,.044,.169,'stone2' if style!='lime' else 'lime1',.029)
    if style=='lime':
        # Distinct plaster panels sit above masonry footings, narrower end posts,
        # a slight recessed surround, and stagger-jointed lower stone.
        for c in range(max(1,round((b-a)/1.38))):
            num=max(1,round((b-a)/1.38));aa=a+c*(b-a)/num+.022;bb=a+(c+1)*(b-a)/num-.022
            face=(d-.156,d-.130) if side>0 else (d+.13,d+.156)
            wall.solid(aa,bb,*face,.19,H-.115,'lime1' if c%3 else 'lime2',.020)
            col=(d-.172,d-.137) if side>0 else (d+.137,d+.172)
            for t in (aa+.06,bb-.06):trim.solid(t-.031,t+.031,*col,.185,H-.098,'lime2',.012)
    else:
        kinds=('brick1','brick2','brick3') if style=='brick' else ('stone1','stone2','stone3')
        cell=.37 if style=='brick' else .51
        for j in range(courses):
            s=a+(-cell*.50 if j%2 else -.014)
            while s<b-.04:
                w=cell*rng.uniform(.79,1.23)
                x,y=max(a+.012,s+.013),min(b-.012,s+w-.022)
                for q in (-1,1):
                    face=(d-.155,d-.133) if q<0 else (d+.133,d+.155)
                    wall.veneer(x,y,d+.133*q,d+.155*q,.156+j*rh,.156+(j+1)*rh-.013,rng.choices(kinds,weights=(7,2,1))[0])
                s+=w
    # Beveled cap plus undercut eave-like thin drip joint.
    trim.solid(a-.026,b+.026,d-.193,d+.193,H-.068,H+.029,'cap',.029)
    trim.solid(a-.018,b+.018,d-.128,d+.128,H-.103,H-.064,'stone3',.009)
    return True

def post(s,d,H,style):
    if not guard('pier',rect(s-.243,s+.243,d-.245,d+.245)):return False
    counts['posts']+=1
    c='brick1' if style=='brick' else 'lime1' if style=='lime' else 'stone2'
    for r,lo,hi,m in ((.231,-.045,.12,'stone1'),(.185,.12,H-.091,c),
                      (.204,H-.091,H+.022,'cap'),(.216,H+.022,H+.072,'stone2')):
        trim.solid(s-r,s+r,d-r,d+r,lo,hi,m,.026)
    # Cap pyramid, over the chamfered shaft, not a blank post cube.
    r=.162
    verts=[xyz(x,y,H+.070) for x,y in ((s-r,d-r),(s+r,d-r),(s+r,d+r),(s-r,d+r))]
    verts.append(xyz(s,d,H+.153))
    trim.add(verts,[(0,1,4),(1,2,4),(2,3,4),(3,0,4)],'cap')
    return True

def door_leaf(s,d,a,dir_,w,h,c,k):
    # Stowed-open diagonal leaf. Its own XY bounds remain outside passage.
    def foot(u,v):return s+dir_*u+w*.07*v,d+a*u+v*.095
    def uv(u,v,z):return (*foot(u,v),z)
    corners=[foot(u,v) for u,v in ((0,-.7),(w,-.7),(w,.7),(0,.7))]
    if not guard('stowed open lattice leaf',corners):return False
    arc=.22 if k%2==0 else .12
    def top(u):return h+arc*sin(pi*u/w)
    n=8
    # profiled vertical stiles, two rails and an arched crown with curved braces
    for j in range(n+1):
        u=w*j/n;v=.04
        iron.rod(uv(u,v,.11),uv(u,v,top(u)),.017 if j not in (0,n) else .029,c,6)
    for j in range(n):
        u=w*j/n; v=w*(j+1)/n
        iron.rod(uv(u,0,top(u)),uv(v,0,top(v)),.024,'hardware' if k%3==0 else c,6)
    iron.rod(uv(0,0,.11),uv(w,0,.11),.024,c,6)
    iron.rod(uv(0,0,.57),uv(w,0,.57),.023,c,6)
    iron.rod(uv(.04,0,.19),uv(w-.04,0,.52),.012,'iron',6)
    # symmetric ornamental diamond. Restrain fittings; metal is not high contrast chrome.
    cen=w*.5;R=min(.21,w*.28);Z=.84
    path=[(cen-R,Z),(cen,Z+R),(cen+R,Z),(cen,Z-R),(cen-R,Z)]
    for j in range(4):iron.rod(uv(path[j][0],.23,path[j][1]),uv(path[j+1][0],.23,path[j+1][1]),.011,'hardware',6)
    iron.rod(uv(cen,.29,Z-.02),uv(cen,.41,Z-.02),.041,'hardware',10)
    iron.rod(uv(.02,.15,.23),uv(.02,.15,.35),.037,'iron',8)
    iron.rod(uv(.02,.15,.81),uv(.02,.15,.92),.030,'iron',8)
    counts['small_fittings']+=3
    return True

def path(item):
    m,sg,lo,hi,w=(item[k] for k in ('mid','side','start','far','gap'))
    # Preserve awkward lot alignment visibly as an eased approach, not fake cadastral polygons.
    length=hi-lo
    k=item['lean']
    def s_at(y):return m+k*sin((y-lo)/length*pi*.83)
    def loc(y,t,h):return xyz(s_at(y)+t,sg*y,h)
    def quad(aa,bb,lo,hi,h,mat):
        p=[loc(lo,aa,h),loc(lo,bb,h),loc(hi,bb,h),loc(hi,aa,h)]
        pave.add(p,[(0,1,2,3)] if sg>0 else [(3,2,1,0)],mat)
    span=min(w*.46,1.62)
    grid=[lo+(hi-lo)*j/max(3,ceil(length/.64)) for j in range(max(3,ceil(length/.64))+1)]
    poly=[(s_at(y)-span,sg*y) for y in grid]+[(s_at(y)+span,sg*y) for y in reversed(grid)]
    if not guard('approach hardscape',poly):return False
    N=max(3,ceil(length/.64))
    for j in range(N):
        a=lo+j*length/N;b=lo+(j+1)*length/N
        quad(-span,span,a,b,.025,'gravel')
        if item['drive']:
            for kk in (-1,1):
                c=kk*.76
                # Recessed saw joints and an aggregate strip between actual .64m wheel slabs.
                quad(c-.34,c+.34,a+.014,b-.013,.043,('paver1','paver2','paver2','paver3')[(j+kk)%4])
            for lr in (-1,1):
                t=lr*(span-.07)
                quad(t-.041,t+.041,a+.007,b-.006,.043,'paver3' if j%4==0 else 'stone2')
        else:
            for ii in range(2):
                ya=a+(b-a)*ii/2+.006;yb=a+(b-a)*(ii+1)/2-.006
                M=3
                for jj in range(M):
                    xa=-span+2*span*jj/M+.009;xb=-span+2*span*(jj+1)/M-.009
                    quad(xa,xb,ya,yb,.044,('paver1','paver2','paver3','paver2')[(j*2+ii+jj)%4])
    counts['vehicle_track_approaches' if item['drive'] else 'pedestrian_paver_approaches']+=1
    return True

for idx,item in enumerate(plans):
    if not any(key==item['anchor'] for key,_ in rblocks):raise RuntimeError('Required map building absent: '+str(item['anchor']))
    s,d,g=item['mid'],item['side']*item['depth'],item['gap']
    a=s-item['left'];b=s+item['right']
    left=s-g*.5; right=s+g*.5; H=item['wall'];typ=item['type']
    # Separate clearance-gated assets: rejection of a conflict removes that asset, never the road.
    A0=build_wall(a,left-.11,d,H,typ,item['side'])
    B0=build_wall(right+.11,b,d,H*.96,typ,item['side'])
    for xx,h in ((a+.15,H+.03),(left-.255,H+.18),(right+.255,H+.18),(b-.15,H+.02)):
        post(xx,d,h,typ)
    w=min(1.16,g*.515)
    # Leaves are stationed outside the OPEN gateway, rather than across it.
    p=door_leaf(left-.084,d+item['side']*.26,.27*item['side'],-1,w,H*.83,item['fin'],idx)
    q=door_leaf(right+.084,d+item['side']*.26,.36*item['side'],1,w,H*.79,item['fin'],idx+1)
    if p and q:counts['open_gate_pairs']+=1
    # Wrapped posts and short return piers imply yards without claiming full property lines.
    if idx%3!=2:
        for xx in (a+.22,b-.22):
            dd=d+item['side']*.53
            if guard('short yard return',rect(xx-.17,xx+.17,min(d,dd)-.10,max(d,dd)+.12)):
                trim.solid(xx-.112,xx+.112,min(d,dd),max(d,dd),-.039,H*.65,'stone1' if typ=='stone' else 'lime1',.035)
                trim.solid(xx-.138,xx+.138,min(d,dd)-.026,max(d,dd)+.026,H*.64,H*.735,'cap',.024)
                counts['end_returns']+=1
    do=path(item)
    summaries.append(dict(name=item['name'],anchor_osm=item['anchor'],station=s,gate_clear_m=g,
                          paved_entry=do,both_boundary_wings=A0 and B0,door_leaves_both=p and q))
    # Low dry ledge with bracketed wood/stone cap, never a fake tree or garden decoration.
    if idx in (0,2,4):
        ss=b-.66;dd=d+item['side']*.61
        if guard('integrated sitting ledge',rect(ss-.63,ss+.63,dd-.23,dd+.23)):
            for x in (ss-.39,ss+.39):trim.solid(x-.088,x+.088,dd-.16,dd+.16,-.04,.39,'stone1',.03)
            trim.solid(ss-.60,ss+.60,dd-.221,dd+.221,.39,.51,'cap',.036)
            counts['small_fittings']+=1

assert counts['walls']>=10 and counts['vehicle_track_approaches']>=3 and counts['pedestrian_paver_approaches']>=1,(counts,blocked)
collection=bpy.data.collections.new('Rudaki original private frontage design')
scene.collection.children.link(collection)
selection=[o for lane in (wall,trim,iron,pave) if (o:=lane.finish(collection))]
bpy.ops.object.select_all(action='DESELECT')
for obj in selection:obj.select_set(True)
bpy.context.view_layer.objects.active=selection[0]
tri=0
for obj in selection:obj.data.calc_loop_triangles();tri+=len(obj.data.loop_triangles)
assert tri<=66000,tri
r=float(min_walk)
frame={'source_blend_sha256':input_sha,'building_map_anchors':[p['anchor'] for p in plans],
       'surveyed_yards':False,'source_osm_way':398042157,'station_coverage_m':[20,132],
       'output_free_walk_width_to_nearest_authored_yard_m':r,'rays_actual_road_walk_and_buildings':ray_count,
       'accepted_footprints':len(admitted),'preflight_rejections':blocked,
       'planned_exterior_yards':summaries,'counts':counts,'triangles':tri,'objects':len(selection),
       'quality_status':'Blender artwork only. UE collision, FPS, APK not verified. No door interiors; gateways static open.'}
objlist=[{'name':o.name,'vertices':len(o.data.vertices),'faces':len(o.data.polygons)} for o in selection]
frame['mesh_batches']=objlist
bpy.ops.export_scene.gltf(filepath=str((args.out/'Panj_Rudaki_Courtyards.glb').resolve()),export_format='GLB',
                         use_selection=True,export_animations=False,export_cameras=False,export_lights=False)
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str((args.out/'Panj-Independent.blend').resolve()),compress=True)
frame['overlay_sha256']=sha(args.out/'Panj_Rudaki_Courtyards.glb')
frame['output_blend_sha256']=sha(args.out/'Panj-Independent.blend')
assert sha(source)==input_sha
(args.out/'courtyards_QA.json').write_text(json.dumps(frame,indent=2)+'\n')
(args.out/'courtyard_footprints.json').write_text(json.dumps(admitted,indent=2)+'\n')
print('Rudaki Courtyard artwork:',json.dumps(frame),flush=True)
