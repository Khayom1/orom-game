"""Original fictional low-valley school kit. Rebuild in this directory: python3 build.py."""
from pathlib import Path
from hashlib import sha256
import json, struct
import numpy as np

ROOT=Path(__file__).resolve().parent
C=dict(wall='f5e2b6', dark='294746', blue='4a9193', sky='8eb9bb', slate='425e6b',
       terra='bf6243', brick='97452e', glint='db8865', leaf='427463', gold='eab058',
       wood='9d5835', oak='c88b51', ivory='fff4da', mint='bdcfb4', deck='d4baa1',
       base='957f6e', floor='e2c9a3', metal='385455', book='c55135', cream='fff2ce')
def vec(p): return np.array(p,dtype=np.float64)
def norm(v): return v / np.linalg.norm(v)
def rgb(k): return np.array(bytes_to_rgb(C[k]))
def bytes_to_rgb(h):return list(bytes.fromhex(h))
def linear(k):return np.rint(255*((rgb(k)/255+.055)/1.055)**2.4).astype(np.uint8).tolist()
def output(name,d):
    (ROOT/name).write_text(json.dumps(d,indent=2,ensure_ascii=False)+'\n',encoding='utf-8')

class Shape:
    def __init__(self,name,pivot=(0,0,0)):
        self.name,self.pivot=name,vec(pivot)
        self.p=[]; self.n=[]; self.c=[]; self.i=[]
    def face(self,k,*points):
        vs=[vec(p)-self.pivot for p in points]
        n=norm(np.cross(vs[1]-vs[0],vs[2]-vs[0]))
        start=len(self.p)
        assert np.isfinite(n).all()
        color=linear(k)+[255]
        for v in vs:
            self.p.append(v); self.c.append(color); self.n.append(n)
        for j in range(1,len(vs)-1):
            self.i.extend((start,start+j,start+j+1))
    def box(self,k,x,y,z,w,h,d,ang=0):
        # Positive X rotation, in radians. Origin at box center.
        assert min(w,h,d)>0
        a,b=np.sin(ang),np.cos(ang)
        p=[(x+u*w/2,y+v*b*h/2-t*a*d/2,z+v*a*h/2+t*b*d/2)
           for t in [-1,1] for v in [-1,1] for u in [-1,1]]
        for f in ((0,2,3,1),(4,5,7,6),(2,6,7,3),(0,1,5,4),(0,4,6,2),(1,3,7,5)):
            self.face(k,*[p[i] for i in f])
    def front(self,k,x,y,z,w,h):
        self.face(k,(x-w/2,y-h/2,z),(x+w/2,y-h/2,z),
                  (x+w/2,y+h/2,z),(x-w/2,y+h/2,z))

def write_glb(path,shapes):
    meta=dict(asset=dict(version='2.0',generator='OROM / LR087 / school'),scene=0,
              scenes=[dict(nodes=list(range(len(shapes))))],nodes=[],meshes=[],
              materials=[dict(name='School_MatteVertexTint',
                              pbrMetallicRoughness=dict(metallicFactor=0,roughnessFactor=.83))],
              accessors=[],bufferViews=[])
    blob=bytearray()
    def add(a,kind,ctype,dtype,bounds=False):
        v=np.array(a,dtype=dtype)
        data=v.tobytes()
        idx=len(meta['accessors'])
        meta['bufferViews'].append(dict(buffer=0,byteOffset=len(blob),byteLength=len(data),
                                        target=34963 if kind=='SCALAR' else 34962))
        blob.extend(data);blob.extend(bytes(-len(blob)%4))
        ac=dict(bufferView=idx,componentType=ctype,count=len(v),type=kind)
        if ctype==5121:ac['normalized']=True
        if bounds:ac.update(min=v.min(axis=0).tolist(),max=v.max(axis=0).tolist())
        meta['accessors'].append(ac)
        return idx
    for i,s in enumerate(shapes):
        assert len(s.p)<65536
        attrs=dict(POSITION=add(s.p,'VEC3',5126,'<f4',True),NORMAL=add(s.n,'VEC3',5126,'<f4'),
                   COLOR_0=add(s.c,'VEC4',5121,'u1'))
        prim=dict(attributes=attrs,indices=add(s.i,'SCALAR',5123,'<u2'),material=0)
        meta['meshes'].append(dict(name=s.name,primitives=[prim]))
        meta['nodes'].append(dict(name=s.name,mesh=i,translation=s.pivot.tolist()))
    meta['buffers']=[dict(byteLength=len(blob))]
    js=json.dumps(meta,separators=(',',':')).encode()
    js+=b' '*(-len(js)%4)
    out=struct.pack('<4sIII4s',b'glTF',2,28+len(js)+len(blob),len(js),b'JSON')+js
    out+=struct.pack('<I4s',len(blob),b'BIN\0')+blob
    path.write_bytes(out)

def label(s):
    # Hand-drawn strokes, no text asset, trademark, institution number or font.
    s.front('blue',0,2.76,4.539,3.92,.60)
    for x in (-1.81,1.81):
        s.face('gold',(x-.12,2.76,4.547),(x,2.64,4.547),(x+.12,2.76,4.547),(x,2.88,4.547))
    # Tajik МАКТАБ. Serif-free broad strokes preserve legibility at game scale.
    chars={
      'М':[(0,0,0,7),(0,7,2.5,3),(2.5,3,5,7),(5,7,5,0)],
      'А':[(0,0,2.5,7),(2.5,7,5,0),(.9,2.4,4.1,2.4)],
      'К':[(0,0,0,7),(0,3.25,4.6,7),(1.7,4.5,5,0)],
      'Т':[(0,7,5,7),(2.5,7,2.5,0)],
      'Б':[(0,7,5,7),(0,7,0,0),(0,3.6,3.9,3.6),(3.9,3.6,5,2.7),
           (5,2.7,5,.9),(5,.9,3.9,0),(3.9,0,0,0)]}
    for j,ch in enumerate('МАКТАБ'):
        for x,y,u,v in chars[ch]:
            a=vec([x,y]);b=vec([u,v]);t=norm(b-a)*.50;r=np.array([t[1],-t[0]])
            pts=[((j-2.5)*.505+(px-2.5)*.063,2.76+(py-3.5)*.053,4.545)
                 for px,py in [a-t+r,b+t+r,b+t-r,a-t-r]]
            s.face('ivory',*pts)

def create(near):
    shell=Shape('School_Pavilion')
    b=shell.box; f=shell.front
    # Foundation top y=0, flush approach, long roof over shaded gallery.
    b('base',0,-.13,0,11.2,.24,8.7)
    b('deck',0,-.015,0,11.16,.03,8.66)
    b('floor',0,-.009,-.9,10.3,.02,6.4)
    b('wall',0,1.64,-4.15,10.8,3.28,.30)
    for side in [-1,1]:
        b('wall',side*5.25,1.64,-.8,.30,3.28,6.40)
        b('wall',side*3.20,1.64,2.55,4.4,3.28,.30)
        b('blue',side*3.2,.32,2.71,4.4,.64,.034)
        b('blue',side*5.412,.32,-.95,.03,.64,6.7)
        b('blue',side*5.412,.32,2.55,.03,.64,.30)
        for x in (2.665,4.36):
            x*=side
            b('ivory',x,1.8,2.735,1.55,1.95,.1)
            f('slate',x,1.8,2.79,1.40,1.81)
            if near:
                for y,h,col in [(1.55,1.20,'slate'),(2.46,.49,'sky')]:
                    for dx in (-.34,.34):
                        f(col,x+dx,y,2.795,.625,h)
                f('ivory',x,1.8,2.80,.065,1.8)
                f('ivory',x,2.18,2.801,1.39,.07)
                b('deck',x,.79,2.80,1.60,.085,.30)
                b('oak',x,2.85,2.753,1.62,.09,.13)
        # Substantial square posts, splayed capitals, paired wooden detailing.
        for x in (1.38,5.04):
            x*=side
            b('wood',x,1.55,4.00,.19,3.1,.19)
            if near:
                for y,w,h,k in [(.21,.34,.42,'base'),(.46,.26,.09,'oak'),
                                 (2.66,.26,.10,'oak'),(2.78,.34,.14,'wood'),(2.92,.54,.14,'oak')]:
                    b(k,x,y,4.,w,h,w)
        for z in (-2.82,-.81,1.18):
            b('ivory',side*5.425,1.85,z,.08,1.9,1.53)
            b('slate',side*5.48,1.85,z,.04,1.77,1.40)
            if near:
                b('sky',side*5.509,2.455,z,.027,.50,1.39)
                b('ivory',side*5.525,1.85,z,.034,1.79,.071)
                b('ivory',side*5.525,2.18,z,.036,.057,1.39)
                b('deck',side*5.48,.862,z,.28,.083,1.68)
                b('ivory',side*5.068,1.85,z,.067,1.9,1.53)
                b('sky',side*5.02,1.85,z,.051,1.77,1.40)
                b('ivory',side*4.98,1.85,z,.04,1.76,.07)
                b('ivory',side*4.98,2.18,z,.04,.06,1.38)
        b('wood',side*1.64,3.04,4.225,.125,.11,.465)
        if near:
            for y in (3.70,3.805,3.91,4.015):
                b('wood',side*5.42,y,0,.065,.070,.80-(y-3.7)*.60)
    b('wall',0,2.84,2.55,2,.88,.30)
    b('wood',0,3.09,4.0,11.2,.22,.27)
    b('dark',0,2.76,4.47,4.04,.70,.13)
    label(shell)
    # Continuous gable, roof slope lowered into prolonged eaves.
    for sign in [-1,1]:
        x=sign*5.4
        pts=[(x,3.28,-4.3),(x,3.28,4.3),(x,5.0,0)]
        if sign==1:pts.reverse()
        shell.face('wall',*pts)
    for sign in [-1,1]:
        a=sign*np.arctan(.4);span=np.sqrt(4.75**2+1.90**2)
        b('terra',0,4.096,sign*2.375,11.84,.112,span,a)
        b('brick',0,3.14,sign*4.75,11.92,.18,.1)
        if near:
            for x in np.linspace(-5.78,5.78,27):
                b('glint',x,4.164,sign*2.402,.032,.045,span,a)
            for x in (-5.92,5.92):b('brick',x,4.096,sign*2.375,.07,.20,span+.09,a)
    b('brick',0,5.088,0,11.92,.113,.18)
    if not near:return [shell]
    b('ivory',0,3.27,-.83,10.3,.12,6.7)
    # The lower-rate mesh is exterior only. Here wide leaves are parked flat.
    leaves=[]
    for side in [-1,1]:
        x=1.01*side
        b('wood',x,1.22,2.72,.12,2.44,.10)
        leaf=Shape('School_Door_'+('L' if side<0 else 'R'),(side*.95,.015,2.835))
        leaf.box('wood',side*1.42,1.20,2.835,.94,2.37,.066)
        for y,h,k in [(.66,1.04,'oak'),(1.78,.94,'blue')]:
            leaf.box(k,side*1.42,y,2.876,.75,h,.025)
        leaf.box('gold',side*1.78,1.02,2.92,.055,.26,.072)
        leaves.append(leaf)
    b('wood',0,2.454,2.72,2.14,.117,.125)
    for x in (-2.7,2.7):
        b('metal',x,3.16,-1.0,1.64,.08,.29)
        b('ivory',x,3.10,-1.0,1.53,.051,.23)
    # Framed opaque interior panes and painted wainscot.
    for side in [-1,1]:
        for x in (2.665,4.36):
            x*=side
            b('ivory',x,1.79,2.37,1.54,1.96,.07)
            b('sky',x,1.79,2.325,1.39,1.81,.03)
            b('ivory',x,1.78,2.30,.055,1.78,.04)
        b('mint',side*5.087,.61,-.8,.04,1.22,6.4)
        b('mint',side*3.04,.43,2.37,4.08,.86,.061)
    b('mint',0,.57,-3.986,10.14,1.14,.04)
    # Framed classroom blackboard and illustrative addition in chalk.
    b('wood',0,1.62,-3.93,3.88,1.49,.10)
    b('dark',0,1.62,-3.871,3.70,1.33,.027)
    b('oak',0,.912,-3.78,3.87,.063,.18)
    for j,m in enumerate(('1','+','1','=','2')):
        x=(j-2)*.51
        for dx,dy,w,h in {'1':[(0,0,.040,.4)],'+':[(0,0,.28,.04),(0,0,.04,.28)],
              '=':[(0,.065,.26,.04),(0,-.065,.26,.04)],'2':[(0,.18,.24,.04),
              (.10,.09,.04,.18),(0,0,.24,.04),(-.10,-.09,.04,.18),(0,-.18,.24,.04)]}[m]:
            f('cream',x+dx,1.62+dy,-3.85,w,h)
    for x in (-3.44,-1.47,1.47,3.44):
        for z in (-1.54,.0,1.54):
            b('oak',x,.716,z,1.31,.064,.495)
            b('wood',x,.565,z-.196,1.12,.236,.05)
            b('oak',x,.414,z+.585,1.21,.066,.30)
            for dx in (-.526,.526):
                b('metal',x+dx,.35,z,.056,.70,.31)
                b('metal',x+dx,.20,z+.585,.056,.40,.23)
            if x*z>0:
                b('leaf' if x>0 else 'book',x-.23,.77,z,.285,.035,.19)
                b('ivory',x-.23,.795,z,.26,.015,.172)
    b('oak',-3.18,.82,-3.0,1.61,.066,.69)
    for x in (-3.84,-2.52):b('wood',x,.395,-3.0,.09,.79,.612)
    # Short bookcase, small reading collection.
    b('wood',3.22,.65,-3.86,1.62,1.3,.093)
    for x in (2.41,4.03):b('wood',x,.65,-3.67,.077,1.3,.42)
    for y in (.08,.48,.88,1.28):b('oak',3.22,y,-3.67,1.62,.05,.42)
    for i in range(14):
        h=.21+.04*(i%4)
        b(('leaf','book','slate','gold')[i%4],2.58+i*.094,.505+h/2,-3.62,.078,h,.22)
    return [shell,*leaves]

def parse(path):
    raw=path.read_bytes()
    magic,version,size,length,typ=struct.unpack_from('<4sIIII',raw)
    assert magic==b'glTF' and version==2 and size==len(raw) and typ==0x4e4f534a
    m=json.loads(raw[20:20+length])
    n,typ=struct.unpack_from('<II',raw,20+length)
    assert typ==0x004e4942 and n==len(raw)-length-28
    data=raw[length+28:]
    def attr(i):
        a=m['accessors'][i]
        v=m['bufferViews'][a['bufferView']]
        buf=data[v['byteOffset']:v['byteOffset']+v['byteLength']]
        z=np.frombuffer(buf,dtype={5126:'<f4',5123:'<u2',5121:'u1'}[a['componentType']])
        zz=z.reshape(a['count'],-1)
        if 'min' in a:
            assert np.array_equal(zz.min(0),a['min']) and np.array_equal(zz.max(0),a['max'])
        return zz
    all_tris=[];colors=[];verts=0
    for node in m['nodes']:
        prim=m['meshes'][node['mesh']]['primitives'][0]
        pos,normal,tint=[attr(prim['attributes'][a]) for a in ('POSITION','NORMAL','COLOR_0')]
        ind=attr(prim['indices']).reshape(-1,3)
        assert ind.max()<len(pos)==len(tint)==len(normal)
        triangles=pos[ind]+vec(node['translation'])
        cross=np.cross(triangles[:,1]-triangles[:,0],triangles[:,2]-triangles[:,0])
        area2=np.linalg.norm(cross,axis=1)
        assert np.all(area2>1.e-7) and np.isfinite(triangles).all()
        assert np.allclose(cross[:,None,:]/area2[:,None,None],normal[ind],atol=1.e-4)
        all_tris.extend(triangles)
        colors.extend(tint[ind[:,0],:3])
        verts+=len(pos)
    ts=np.array(all_tris)
    meta=dict(file=path.name,sha256=sha256(raw).hexdigest(),bytes=len(raw),
              triangles=len(ts),vertices=verts,primitives=len(m['nodes']),buffers_bytes=n,
              materials=len(m['materials']),bounds_m=np.round([ts.min((0,1)),ts.max((0,1))],4).tolist())
    return ts,np.array(colors)/255.,meta

def collision():
    boxes=[]
    def col(name,x,y,z,w,h,d,kind='static'):
        boxes.append(dict(name=name,role=kind,center_m=[x,y,z],size_m=[w,h,d]))
    col('floor',0,-.13,0,11.2,.26,8.70,'walkable')
    col('rear',0,1.64,-4.15,10.8,3.28,.30)
    col('ceiling',0,3.225,-.83,10.3,.14,6.7)
    col('lintel',0,2.84,2.55,2.14,.89,.52)
    col('beam',0,3.09,4.0,11.2,.22,.27)
    col('sign',0,2.76,4.47,4.04,.70,.16)
    for side,t in [(-1,'west'),(1,'east')]:
        col(t,side*5.28,1.64,-.8,.66,3.28,6.4)
        col(t+'_front',side*3.17,1.64,2.61,4.46,3.28,.68)
        col(t+'_leaf_parked',side*1.42,1.20,2.86,.94,2.37,.20,'replace_when_animating')
        for j,x in enumerate((1.38,5.04)):col(t+'_post_'+str(j),x*side,1.30,4.0,.34,2.60,.34)
        col(t+'_desks_inner',side*1.47,.404,.245,1.31,.808,4.06)
        col(t+'_desks_outer',side*3.44,.404,.245,1.31,.808,4.06)
    col('teacher_table',-3.18,.43,-3.,1.61,.86,.69)
    col('board',0,1.62,-3.86,3.88,1.49,.38)
    col('shelf',3.22,.65,-3.67,1.70,1.3,.42)
    return boxes

def verify_corridor(t,boxes):
    # The central 1.56 m aisle is conservative. Test all visual triangles by
    # interval overlap with its volume, not only the simplified colliders.
    low=vec([-.78,.005,-3.56]);high=vec([.78,2.25,4.8])
    def safe(mn,mx):
        return np.any((mx<=low)|(mn>=high),axis=-1)
    assert np.all(safe(t.min(1),t.max(1)))
    for c in boxes:
        x=vec(c['center_m']);e=vec(c['size_m'])/2
        assert safe(x-e,x+e),c
    assert not safe(vec([-.1,.01,2]),vec([.1,.6,3]))
    # Keep an unoccupied turning square at the front of the class.
    a=vec([-.79,.005,-3.57]);b=vec([.79,2.25,-1.99])
    assert np.all(np.any((t.max(1)<=a)|(t.min(1)>=b),axis=-1))
    for c in boxes:
        x=vec(c['center_m']);e=vec(c['size_m'])/2
        assert np.any((x+e<=a)|(x-e>=b)),c

def run():
    boxes=collision();tiers={}
    for near,tri_max,byte_max in [(True,6500,440000),(False,730,48000)]:
        name='near' if near else 'far'
        path=ROOT/('school_'+name+'.glb')
        write_glb(path,create(near))
        t,_,stats=parse(path)
        assert stats['triangles']<=tri_max and stats['bytes']<=byte_max,stats
        verify_corridor(t,boxes)
        tiers[name]=stats
    assert np.max(np.abs(vec(tiers['near']['bounds_m'])-vec(tiers['far']['bounds_m'])))<.075
    assert tiers['far']['triangles']*3 < tiers['near']['triangles']
    output('school.json',dict(asset='OROM_School_LR087',units='m',up='+Y',front='+Z',
             origin='center of foundation at grade',tiers=tiers,
             palette_srgb=C,material='matte vertex tint, opaque; roughness 0.83',
             foundation_xz_m=[11.2,8.7],approach_center_m=[0,0,4.35],
             door_center_m=[0,0,2.55],nominal_aperture_m=[1.9,2.39],
             verified_axis_clear_m=[1.56,2.245],static_strip_z_interval_m=[-3.56,4.8],
             turning_square_m={'center_xz':[0,-2.78],'side_m':1.58},
             static_open_leaf_hinges_m=[[-.95,.015,2.835],[.95,.015,2.835]],
             signage='МАКТАБ',proxies=boxes,
             center_stop_z_m=-2.78,
             limits='Body-clearance AABBs only. No roof traversal, moving leaf, terrain, camera or runtime verification.'))
    print(json.dumps(tiers,indent=2))
if __name__=='__main__':run()

