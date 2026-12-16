"""OROM LR-087 / Suman. A fictional village waiting room, not a real site.
Build into an explicit empty folder with Python 3.10+ (standard library only).
"""
import hashlib, json, math, struct, sys, zlib
from pathlib import Path
from math import sin, cos, pi, sqrt

# Original seven-row Cyrillic bitmap alphabet, not a font extract.
GLYPH = {
    'М': [17,27,21,21,17,17,17], 'А': [14,17,17,31,17,17,17],
    'Р': [30,17,17,30,16,16,16], 'К': [17,18,20,24,20,18,17],
    'З': [14,17,1,6,1,17,14], 'И': [17,17,19,21,25,17,17],
    'С': [14,17,16,16,16,17,14], 'Л': [15,9,9,9,9,9,17],
    'О': [14,17,17,17,17,17,14], 'Т': [31,4,4,4,4,4,4],
    'Б': [31,16,16,30,17,17,30], 'У': [17,17,17,15,1,1,14],
    ' ': [0]*7,
}
GLYPH['Ӣ'] = [31,0]+GLYPH['И']
GLYPH['Қ'] = GLYPH['К']+[1,1]
SIGNS = ['МАРКАЗИ САЛОМАТӢ','ҚАБУЛ']

def atlas():
    # Two opaque panels in a single 512 x 128 texture, top row first.
    ink = bytes.fromhex('fff2cd')
    pixels = [[bytes.fromhex('105358')]*512 for _ in range(128)]
    for idx, text in enumerate(SIGNS):
        left = (512-(6*len(text)-1)*5)//2
        for j,ch in enumerate(text):
            for y,mask in enumerate(GLYPH[ch]):
                for x in range(5):
                    if mask & (16>>x):
                        off = left+(6*j+x)*5
                        start = 14+y*5+64*idx-(10 if ch=='Ӣ' else 0)
                        for row in pixels[start:start+5]:
                            row[off:off+5] = [ink]*5
    def chunk(name, data):
        return struct.pack('>I',len(data))+name+data+struct.pack('>I',zlib.crc32(name+data))
    data = b''.join(b'\x00'+b''.join(row) for row in pixels)
    return (b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>2I5B',512,128,8,2,0,0,0))
            +chunk(b'IDAT',zlib.compress(data,9))+chunk(b'IEND',b''))

def delta(a,b): return tuple(x-y for x,y in zip(a,b))
def cross(a,b):
    x,y,z=a; u,v,w=b
    return (y*w-z*v, z*u-x*w, x*v-y*u)
def unit(a):
    l=sqrt(sum(x*x for x in a))
    assert l>1e-8
    return tuple(x/l for x in a)
def lin(rgb):
    return tuple(round((x/12.92 if x<=.04045 else ((x+.055)/1.055)**2.4)*255)
                 for x in (v/255 for v in bytes.fromhex(rgb))) + (255,)

class Mesh:
    def __init__(self):
        self.groups = [([],[]),([],[])]
    def face(self, pts, color, uv=None):
        normal=unit(cross(delta(pts[1],pts[0]),delta(pts[2],pts[0])))
        vertices, ix=self.groups[int(uv is not None)]
        base=len(vertices)
        for k,v in enumerate(pts):
            vertices.append((*v,*normal,*(uv[k] if uv else lin(color))))
        for k in range(1,len(pts)-1):
            ix.extend((base,base+k,base+k+1))
    def box(self, x,y,z, w,h,d, c, rise=0, slant=0):
        # (x,y,z) is bottom centre; optional shear in local z and x.
        p=[(x+i*w/2,y+h*j+k*rise/2+i*slant/2,z+k*d/2)
           for j in (0,1) for k in (-1,1) for i in (-1,1)]
        for order in [(0,1,3,2),(6,7,5,4),(2,3,7,6),(1,0,4,5),(3,1,5,7),(0,2,6,4)]:
            self.face([p[k] for k in order],c)
    def taper(self,x,y,z,r,t,h,c,n=8):
        a,b=[[(x+radius*cos(i*2*pi/n),level,z+radius*sin(i*2*pi/n)) for i in range(n)]
             for radius,level in ((r,y),(t,y+h))]
        self.face(a,c); self.face(b[::-1],c)
        for i in range(n):
            self.face([a[i-1],b[i-1],b[i],a[i]],c)
    def sign(self,x,y,z,w,h,idx=0):
        u,v=(.002,.998) if idx==0 else (.321,.679)
        lo,hi=idx*.5+.008,idx*.5+.492
        self.face([(x-w/2,y,z),(x+w/2,y,z),(x+w/2,y+h,z),(x-w/2,y+h,z)],
                  None,[(u,hi),(v,hi),(v,lo),(u,lo)])
    def export(self, tier):
        # Two primitives: linear COLOR_0 paint and a shared opaque sign atlas.
        blob=bytearray(); views=[]; attrs=[]; pieces=[]
        def buf(data):
            index=len(views)
            views.append(dict(buffer=0,byteOffset=len(blob),byteLength=len(data)))
            blob.extend(data); blob.extend(b'\0'*(-len(blob)%4))
            return index
        def add(seq,fmt,num,kind,**extra):
            idx=len(attrs)
            arr = b''.join(struct.pack('<'+fmt,*p) for p in seq)
            attrs.append(dict(bufferView=buf(arr),componentType=num,count=len(seq),type=kind,**extra))
            return idx
        for j,(vertices,ix) in enumerate(self.groups):
            assert len(vertices)<65536 and 0<=min(ix)<=max(ix)<len(vertices)
            pos=[x[:3] for x in vertices]
            f=lambda v: struct.unpack('<f',struct.pack('<f',v))[0]
            a=dict(POSITION=add(pos,'3f',5126,'VEC3',min=[f(min(k)) for k in zip(*pos)],
                                               max=[f(max(k)) for k in zip(*pos)]),
                   NORMAL=add([x[3:6] for x in vertices],'3f',5126,'VEC3'))
            if j: a['TEXCOORD_0']=add([v[6:] for v in vertices],'2f',5126,'VEC2')
            else: a['COLOR_0']=add([v[6:] for v in vertices],'4B',5121,'VEC4',normalized=True)
            pieces.append(dict(attributes=a,indices=add([(n,) for n in ix],'H',5123,'SCALAR'),material=j))
        png=buf(atlas())
        mats=[dict(name='Chalk, timber and standing seam',pbrMetallicRoughness=dict(metallicFactor=0,roughnessFactor=.84)),
              dict(name='Hand-lettered enamel',pbrMetallicRoughness=dict(
                  baseColorTexture=dict(index=0),roughnessFactor=.63,metallicFactor=0))]
        g=dict(asset=dict(version='2.0',generator='OROM J2 Suman 1'),scene=0,scenes=[dict(nodes=[0])],
               nodes=[dict(name='Suman_'+tier,mesh=0)],meshes=[dict(primitives=pieces)],
               images=[dict(bufferView=png,mimeType='image/png')],textures=[dict(source=0,sampler=0)],
               samplers=[dict(magFilter=9728,minFilter=9987,wrapS=33071,wrapT=33071)],
               materials=mats,buffers=[dict(byteLength=len(blob))],bufferViews=views,accessors=attrs)
        raw=json.dumps(g,separators=(',',':')).encode()
        raw+=b' '*(-len(raw)%4)
        file=struct.pack('<4sIII4s',b'glTF',2,28+len(raw)+len(blob),len(raw),b'JSON')+raw
        file+=struct.pack('<I4s',len(blob),b'BIN\0')+blob
        return file,dict(vertices=sum(len(v) for v,_ in self.groups),triangles=sum(len(i)//3 for _,i in self.groups),
                         bytes=len(file),sha256=hashlib.sha256(file).hexdigest(),primitives=2,
                         bounds_m=[[round(a,5) for a in attrs[0][k]] for k in ('min','max')])

def make(near):
    geo=Mesh(); b=geo.box
    lime='f4e8cb'; ice='e5f2e7'; celadon='8bb9ac'; blue='356e72'; dark='1c484f'
    roof='3d7371'; plum='973c36'; ochre='e7b55f'; walnut='73422e'; pear='bc7544'
    pebble='a49e8e'; chalk='faf2de'; rail='638582'; glass='577180'
    def pot(x,y,z):
        geo.taper(x,y,z,.16,.246,.37,'b05b42')
        geo.taper(x,y+.325,z,.25,.25,.06,'db9561')
        geo.taper(x,y+.385,z,.21,.21,.01,walnut)
        for k in range(9):
            a=k*2*pi/9
            u,v=cos(a),sin(a)
            tip=(x+.32*u,y+.62+.15*(k%3),z+.32*v)
            p=(x,y+.39,z)
            left=(x+.18*u+.08*v,y+.59,z+.18*v-.08*u)
            right=(x+.18*u-.08*v,y+.59,z+.18*v+.08*u)
            for poly in [(left,p,right),(left,right,tip)]:
                c=['426e56','6c924a','759c6b'][k%3]
                geo.face(poly,c);geo.face(poly[::-1],c)
    # Floor datum, wall pieces and a true void all the way through the entrance.
    b(0,0,0,10.8,.22,6.4,pebble)
    b(0,.22,-3.11,10.8,3.2,.18,lime)
    for s in (-1,1):
        b(5.31*s,.22,0,.18,3.2,6.04,lime)
        b(3.18*s,.22,3.11,4.44,3.2,.18,lime)
        b(3.18*s,.22,3.223,4.44,.72,.046,celadon)
        b(5.422*s,.22,0,.044,.72,6.4,celadon)
        b(.92*s,.22,3.11,.08,2.34,.24,dark)
        if near:
            b(3.19*s,.91,3.25,4.42,.057,.04,blue)
            b(5.454*s,.91,0,.035,.057,6.4,blue)
            b(5.29*s,.22,3.245,.22,3.17,.1,chalk)
            # Two open traditional blue painted doors, parked against the facade.
            b(1.4*s,.22,3.31,.88,2.25,.072,blue)
            for y,h in [(.36,.71),(1.23,1.08)]:
                b(1.4*s,y,3.35,.68,h,.012,dark)
                b(1.4*s,y+.04,3.36,.59,h-.08,.012,celadon if y>1 else blue)
            b(1.72*s,1.19,3.394,.042,.23,.06,ochre)
        else:
            b(1.4*s,.22,3.31,.88,2.25,.072,blue)
    b(0,2.56,3.11,1.92,.86,.18,lime)
    b(0,2.49,3.13,1.84,.07,.24,dark)
    b(0,.22,-3.222,10.8,.72,.044,celadon)
    if near:
        b(0,.22,-3.012,10.42,.74,.016,celadon)
        b(0,.22,0,10.42,.001,6.02,'e0cdb2')
    # Formal painted windows: opaque reflective impression, no transparency cost.
    def window(x,z,dx,dz,w):
        def strip(ax,y,offset,width,height,depth,col):
            b(x+dx*offset+dz*ax,y,z+dz*offset-dx*ax,
              depth if dx else width,height,width if dx else depth,col)
        strip(0,1.01,.04,w+.18,1.83,.08,chalk)
        strip(0,1.12,.095,w,1.61,.06,dark)
        strip(0,1.19,.13,w-.14,1.47,.04,glass)
        strip(0,.99,.1,w+.3,.105,.28,pebble)
        if not near:
            strip(0,1.18,.165,.059,1.49,.038,chalk)
            strip(0,2.23,.169,w-.12,.059,.04,chalk)
        if near:
            strip(0,2.25,.158,w-.14,.38,.02,'8caaaa')
            strip(0,1.18,.165,.065,1.49,.038,chalk)
            strip(0,2.23,.169,w-.12,.059,.04,chalk)
            strip(0,2.81,.123,w+.3,.097,.31,blue)
            for ax in (-w/2+.13,w/2-.13):
                strip(ax,1.17,.16,.036,1.48,.04,ice)
    for s in (-1,1):
        for x in (2.83,4.41): window(s*x,3.2,0,1,1.14)
        for z in (-1.46,1.46):window(s*5.4,z,s,0,1.62)
        for x in (1.44,4.03):window(s*x,-3.2,0,-1,1.56)
    # Folded hipped sheet roof, cream deep eaves, raised seam details.
    b(0,3.42,0,11.72,.11,7.32,walnut)
    b(0,3.53,0,11.84,.12,7.44,roof)
    L,R=(-2.2,4.88,0),(2.2,4.88,0)
    FL,FR,BL,BR=[(x,3.65,z) for x,z in [(-5.92,3.72),(5.92,3.72),(-5.92,-3.72),(5.92,-3.72)]]
    for poly in ((FL,FR,R,L),(R,BR,BL,L),(BR,R,FR),(FL,L,BL)):
        geo.face(poly,roof)
    b(0,4.84,0,4.51,.085,.15,dark)
    if near:
        for s in (-1,1):
            for i in range(-14,15):
                x=i*.393
                length=min(3.72,5.92-abs(x))
                b(x,3.646+length*.1653226,s*(3.72-length/2),.026,.025,length,dark,-s*length*1.23/3.72)
            for i in range(-8,9):
                z=i*.407; length=3.72-abs(z)
                b(s*(5.92-length/2),3.646+length*.1653226,z,length,.025,.026,dark,0,-s*length*1.23/3.72)
            b(0,3.325,3.24*s,10.91,.1,.11,blue)
            for x in range(-9,10): b(x*.561,3.32,3.43*s,.108,.1,.49,walnut)
    # Covered public porch and straight ramp. At z 5.4 the shared surface is .22 high.
    b(0,0,4.3,4.6,.22,2.2,'c6b29b')
    a,c,e,f,g,h=[(x,y,z) for y,z in ((0,5.4),(.22,5.4),(0,8.7)) for x in (-1.08,1.08)]
    for face in [(g,h,f,e),(c,a,e,f),(a,c,h,g),(a,g,e),(h,c,f)]:
        geo.face(face,'d7cebc')
    for s in (-1,1):
        b(s*1.037,.11,7.05,.086,.092,3.3,rail,-.22)
        b(s*1.015,1.01,7.05,.061,.06,3.3,blue,-.22)
        for t in ((0,1,2,3) if near else (0,3)):
            b(s*1.015,.22-.22*t/3,5.4+1.1*t,.06,.902,.06,blue)
        b(s*1.78,.22,5.04,.2,2.82,.2,walnut)
        b(s*1.78,.22,5.04,.36,.35,.36,pebble)
        b(s*1.78,2.76,5.04,.34,.26,.34,pear)
        if near:
            for y in (.6,.69,2.58,2.69):b(s*1.78,y,5.04,.26,.06,.26,ochre)
            b(s*1.49,2.71,5.04,.61,.12,.12,walnut,0,.45*s)
            pot(s*2.036,.22,4.17)
    b(0,2.99,4.43,4.42,.135,2.36,walnut)
    b(0,3.125,4.43,4.52,.091,2.46,roof)
    b(0,2.506,5.53,3.47,.484,.085,ochre)
    geo.sign(0,2.534,5.575,3.39,.43)
    if near:
        for i in range(-7,8): b(i*.271,3.216,4.43,.02,.025,2.45,dark)
        # A run of carved timber diamonds along the canopy.
        for i in range(-10,11):
            x=i*.195
            geo.face([(x-.07,3.06,5.613),(x,3.01,5.613),(x+.07,3.06,5.613),(x,3.11,5.613)],ochre)
    if near:
        # Entirely invented, single open waiting space. No hidden rooms modeled.
        b(0,.22,-1.86,3.04,.71,.78,blue)
        b(0,.93,-1.86,3.17,.073,.91,pear)
        b(0,.33,-1.46,2.82,.48,.031,celadon)
        b(0,1.53,-2.972,1.78,.62,.06,ochre)
        geo.sign(0,1.574,-2.938,1.68,.53,1)
        for x in (-2.25,2.25):
            b(x,3.34,0,1.4,.07,.35,ice)
            b(x,3.23,0,.86,.11,.24,chalk)
        for s in (-1,1):
            for z in (-1.46,1.46):
                b(5.194*s,1.08,z,.052,1.7,1.65,pear)
                b(5.163*s,1.14,z,.023,1.57,1.51,'b4d6d0')
                b(5.133*s,1.14,z,.04,1.57,.065,chalk)
                b(5.133*s,2.21,z,.04,.065,1.56,chalk)
            for z in (-.91,1.54):
                b(4.41*s,.64,z,1.03,.11,2.17,pear)
                b(4.88*s,.75,z,.095,.58,2.16,walnut)
                for dz in (-.72,0,.72):
                    b(4.38*s,.75,z+dz,.84,.083,.682,'598d84')
                    b(4.81*s,.861,z+dz,.061,.403,.676,'76a9a1')
                for dx in (4.05,4.79):
                    for dz in (-.89,.89):b(dx*s,.22,z+dz,.078,.42,.11,walnut)
            pot(3.39*s,.22,-2.43)
            b(3.29*s,1.47,-2.98,1.48,.97,.07,walnut)
            b(3.29*s,1.54,-2.93,1.34,.83,.04,ice)
            for i,col in enumerate((blue,plum,ochre)):
                x=3.29*s+(i-1)*.405
                b(x,1.682,-2.89,.345,.537,.041,col)
                for j in range(3):
                    b(x,1.77+j*.087,-2.866,.21,.023,.012,chalk)
                b(x,2.08,-2.865,.27,.05,.012,chalk)
        b(-.83,1.003,-1.88,.49,.039,.26,plum)
        b(-.83,1.042,-1.88,.44,.012,.22,chalk)
    return geo.export('near' if near else 'far')

def handoff():
    # Explicit local-space solid proxies for both levels; walkable floor and
    # grade surfaces are separate. Proxies, not mark-up read by the game.
    solids=[]
    def box(tag,*bounds): solids.append({'tag':tag,'min':bounds[:3],'max':bounds[3:]})
    box('rear',-5.4,.22,-3.42,5.4,3.42,-2.84)
    box('upper',-5.4,3.22,-3.2,5.4,4.9,3.2)
    box('lintel',-.88,2.49,3,.88,3.32,3.25)
    box('porch roof',-2.26,2.506,3.2,2.26,3.22,5.66)
    box('desk',-1.585,.22,-2.315,1.585,1.01,-1.405)
    for s in (-1,1):
        def side(tag,x,y,z,u,v,w):
            lo,hi=sorted([x*s,u*s])
            box(tag,lo,y,z,hi,v,w)
        side('front',.88,.22,3,5.43,3.42,3.46)
        side('side',5.11,.22,-3.2,5.68,3.42,3.2)
        side('post',1.6,.22,4.86,1.96,3.1,5.22)
        side('planter',1.7,.22,3.85,2.36,1.24,4.49)
        side('rail',.98,0,5.37,1.08,1.16,8.73)
        side('bench',3.87,.22,-2.01,4.94,1.34,2.64)
        side('planter',3.05,.22,-2.78,3.74,1.22,-2.08)
    return dict(units='metres',axis='Y up, +Z outside, root on grade at centre of 10.8 x 6.4 shell',
                entrance=dict(plane_z=3.11,x=[-.88,.88],y=[.22,2.49],approach='from +Z',
                              landing_xz=[-1.48,3.49,1.48,5.35]),
                walkable=dict(level_boxes_min_max=[[-5.4,0,-3.2,5.4,.22,3.2],[-2.3,0,3.2,2.3,.22,5.4]],
                              ramp_top=[[-1.08,.22,5.4],[1.08,.22,5.4],[1.08,0,8.7],[-1.08,0,8.7]],
                              ramp_cross_section_zy=[[5.4,0],[5.4,.22],[8.7,0]]),
                proxies=solids,signs=SIGNS,route_sweep=dict(z=[8.7,-.47],x=0,radius=.75,height=2.0))
def main(root):
    root.mkdir(parents=True,exist_ok=True)
    meta=handoff()
    path=root/'clinic.json'
    files={}
    for tier in ('near','far'):
        file,info=make(tier=='near')
        assert info['triangles'] <= (8000 if tier=='near' else 1800)
        files[root/f'suman_{tier}.glb']=file
        meta[tier]=info
    files[path]=(json.dumps(meta,ensure_ascii=False,indent=2)+'\n').encode()
    if any(p.exists() or p.is_symlink() for p in files):
        raise SystemExit('Choose a fresh output directory.')
    for k,v in files.items(): k.write_bytes(v)
    print(meta['near'],meta['far'])
if __name__=='__main__':
    main(Path(sys.argv[1]))

