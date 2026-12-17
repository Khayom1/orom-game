"""OROM | a compact district hospital for the Chashmasor settlement.
Blender, metres, Z-up, south public entrance. Rebuild: import exterior; exterior.build().
Procedural, offline textures require Pillow, numpy and a local DejaVu Sans Bold font.
The OROM tessellator and tint pipeline below are shared with the other civic assets.
"""
import bpy
from math import pi, sin, cos, atan2, hypot, sqrt, radians
from mathutils import Matrix,Vector
from pathlib import Path
from collections import defaultdict
import numpy as np
from PIL import Image, ImageDraw, ImageFont
import random, tempfile, os
from functools import lru_cache

E='Weathered_render'; M='Mineral'; T='Joinery'; R='Folded_metal'; S='Enamel'; G='Glazing'


WALL='f4e9d3'; IVORY='fff6e2'; LIME='fff2da'; SAND='ccb99e'
INK='18363b'; INDIGO='25454f'; TEAL='236760'; JADE='3a857d'; MINT='80bbae'
LEAD='3b5057'; STEEL='889294'; BRONZE='b78b50'; HONEY='bc814d'; WOOD='85502e'
# Coordinates in wall-local order. Local +Y points into the building.
FACADES=((0,-4.70,0,16.,(-6.35,-3.20,3.20,6.35),1.025),
         (0,4.70,pi,16.,(-5.90,-2.10,2.10,5.90),1.025),
         (-8,0,-pi/2,9.40,(-2.19,2.19),.975),
         (8,0,pi/2,9.40,(-2.19,2.19),.975))
def _hashnoise(rng,n,kx,ky):
    """Continuous periodic value noise: integer cycle on both tile axes."""
    A=rng.normal(size=(ky,kx)).astype('f')
    xx=np.arange(n,dtype='f')*kx/n; yy=np.arange(n,dtype='f')*ky/n
    ix=xx.astype(np.int32); iy=yy.astype(np.int32)
    x=xx-ix; y=yy-iy; x=x*x*(3-2*x); y=y*y*(3-2*y)
    B=A[:,ix]*(1-x)+A[:,(ix+1)%kx]*x
    return B[iy,:]*(1-y[:,None])+B[(iy+1)%ky,:]*y[:,None]


def _render_coat():
    """A continuous weather atlas on the four elevations, aligned to the
    actual joint lines, jambs, ledges, plinths, portico and rainwater heads."""
    H=416; rng=np.random.default_rng(293018)
    def paint(row):
        _,_,_,length,cs,r=FACADES[row]
        W=1920 if row<2 else 960
        coverage=16.20 if row<2 else 9.6
        def N(u,v):
            a=rng.normal(size=(v,u)).astype('f')
            return np.asarray(Image.fromarray(a).resize((W,H),Image.Resampling.BICUBIC))
        def c(t):return np.clip(t,0.,1.)
        def B(t):return np.exp(-np.minimum(t*t,40))
        def drip(a,h):return c((a-z)*60)*np.exp(-np.maximum(0,(a-z)/h))
        x=np.linspace(-coverage/2,coverage/2,W,dtype='f')[None,:]
        z=np.linspace(3.48,-.08,H,dtype='f')[:,None]
        n=rng.normal(size=(H,W)).astype('f'); size=int(length)
        large=N(size,5); stone=N(size*5,19); marble=N(size*18,76)
        trails=N(size*11,8)+.3*N(size*43,15)
        swirl=N(size*3,23)+.56*marble+.14*n
        chalk=c((.43*large+.7*swirl+.26*n)*1.54)
        pits=c((.6*n+.27*marble-.93)*4)
        raw=236.+5.*large+3.1*stone+3.4*marble+1.45*trails+4.1*n+6.2*chalk-17*pits
        ao=drip(3.28,.21)*c(.67+.19*trails+.14*stone)
        ao+=.55*B((abs(x)-length*.5+.24)/.109)
        base=c((.89-z)*3.8+.091*swirl+.036*trails+.04*n)
        water=drip(3.23,.23)*c(.64+.16*trails+.29*marble)
        for a in cs:
            d=abs(x-a); span=c((r+.117-d)*20)
            ao+=.68*B((d-r-.057)/.091)*c((2.89-z)*25)*c((z-.92)*25)
            ao+=.73*span*drip(.916,.081)
            water+=.67*span*drip(.945,.16)*c(.71+.17*trails+.21*marble)
            water+=span*drip(2.882,.12)*c(.58+.16*trails+.32*marble)
            for s in (-1,1):
                u=a+s*(r+.119)
                water+=drip(.945,rng.uniform(.21,.39))*B((x-u+.014*swirl+.006*trails)/.064)
                water+=.57*drip(.944,.36)*B((x-u-s*.029+.008*swirl)/.016)
                water+=.62*drip(2.901,.58)*B((x-u+.006*large+.006*stone)/.073)*c(.58+.3*trails+.27*marble)
        if row<2:
            ao+=.52*B((abs(x)-7.64)/.123)
            water+=.45*B((abs(x)-7.64+.018*trails+.006*n)/.089)*c(.78+.25*marble+.2*stone)
            for v in (.68,1.57,2.68):water+=drip(v,.42)*B((abs(x)-7.64+.016*marble)/.076)
        if row==0:
            ao+=1.1*B(x/2.17)*B((z-2.99)/.58)
            ao+=.94*B((abs(x)-1.141)/.19)*c((2.59-z)*16)
            water+=.51*B((abs(x)-1.628)/.54)*B((z-.83)/.33)
        if row in (2,3):
            ao+=.64*B(x/.54)*B((z-1.71)/.73)
        # Hairline render checks start only at believable stress points.
        mask=Image.new('L',(W,H)); ink=ImageDraw.Draw(mask)
        for i,a in enumerate(cs):
            if row==0 and i==1:continue
            u=a+(1 if i%2 else -1)*(r+.071)
            h=.948 if i%3 else 2.88; pts=[]
            vx=rng.uniform(.006,.018)*(1 if i%2 else -1)
            for j in range(rng.integers(8,19)):
                pts.append(((u/coverage+.5)*(W-1), (3.48-h)*(H-1)/3.56))
                u+=vx+rng.uniform(-.025,.022); h-=rng.uniform(.008,.032)
            ink.line(pts,fill=int(rng.integers(35,77)),width=1)
        raw-=np.asarray(mask,dtype='f')+ao*37+water*28+base*22
        scuff=c((.39*swirl+.13*n+.46*water+.4*base-.953)*3)
        raw-=scuff*24
        return np.stack([raw+3*base,raw-3*water-4*base,raw-7*water-10*base],axis=2)
    return np.vstack((paint(0),paint(1),np.hstack((paint(2),paint(3)))))

def _ceramic():
    """An original sprout-heart and pulse, Tajik enamel typography, outpatient
    noticeboard, safety frit and a lozenge border derived from woven bands."""
    n=3; im=Image.new('RGB',(1024*n,512*n),'#104747')
    d=ImageDraw.Draw(im); rng=random.Random(3328)
    def p(*vs):return tuple(round(v*n) for v in vs)
    def line(points,col,w=1):
        d.line([p(*q) for q in points],fill=col,width=max(1,round(w*n)),joint='curve')
    def text(s,box,col,track=4,relief=True):
        a=Path('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf')
        font=ImageFont.truetype(str(a) if a.exists() else 'DejaVuSans-Bold.ttf',n*108)
        tile=Image.new('L',(2150*n,194*n)); pen=ImageDraw.Draw(tile)
        x=10*n
        for letter in s:
            pen.text((x,n*10),letter,font=font,fill=255)
            x+=font.getlength(letter)+n*track
        x0,y0,x1,y1=p(*box)
        mask=tile.crop(tile.getbbox()).resize((x1-x0,y1-y0),Image.Resampling.LANCZOS)
        if relief:
            im.paste('#072d34',(x0+n,y0+3*n,x1+n,y1+3*n),mask)
            im.paste('#f3e5c5',(x0,y0-n,x1,y1-n),mask)
        im.paste(col,(x0,y0,x1,y1),mask)
    def pulse(x,y,r):
        def xy(a,b):return (x+a*r,y+b*r)
        pts=[]
        for j in range(97):
            a=j*pi/48
            pts.append(xy(.060*sin(a)**3*16, -.060*(13*cos(a)-5*cos(2*a)-2*cos(3*a)-cos(4*a))-.123))
        line(pts,'#a6e6cb',r*.086)
        line([xy(u,v) for u,v in ((-1.14,-.02),(-.43,-.02),(-.29,-.25),(-.078,.33),(.155,-.42),(.27,-.02),(1.14,-.02))],'#fff6de',r*.084)
        d.ellipse(p(x-.065*r,y-.079*r,x+.065*r,y+.047*r),fill='#fff2d9')
        def leaf(points,col):d.polygon([p(*xy(*v)) for v in points],fill=col)
        leaf([(-.045,-.58),(-.015,-.845),(.19,-1.06),(.48,-1.095),(.361,-.81),(.166,-.66)],'#ebbb71')
    # Lighter at the rolled upper lip, darker under the lower edge.
    for y in range(188):
        t=y/187.; g=round(14*cos((t-.12)*pi))
        line([(0,y),(1023,y)],(14+g//2,82+g,83+g),1.4)
    for i,c,w in ((4,'#0c373a',6),(8,'#88bdb3',2.4),(13,'#2f7a72',1)):
        d.rounded_rectangle(p(i,1+i,1023-i,187-i),radius=14*n,outline=c,width=round(n*w))
    for x in (23,1000):
        for y in (23,165):
            for r,c in ((4.2,'#082d34'),(3.2,'#749996'),(2.4,'#add9cd')):
                d.ellipse(p(x-r,y-r,x+r,y+r),fill=c)
            line([(x-1.3,y+1.3),(x+1.3,y-1.3)],'#3b514e',.8)
    pulse(101,99,64); line([(193,38),(193,150)],'#a3cfbc',2)
    text('БЕМОРХОНА',(230,51,975,136),'#fffbe7',6)
    # Landing sign and the leaf/light safety stripe on the glass door.
    d.rectangle(p(0,199,672,277),fill='#e9f2df')
    for v in (204,271):line([(1,v),(671,v)],'#70afa2',2)
    text('ҚАБУЛГОҲ',(134,213,536,266),'#16565b',9,False)
    for u in (56,616):
        line([(u-30,237),(u-6,237),(u-1,216),(u+4,252),(u+8,237),(u+31,237)],'#288781',3.4)
    d.rectangle(p(1,290,672,377),fill='#1c7772')
    for i in range(10):
        u=34+i*67
        line([(u-28,335),(u-9,335),(u-4,321),(u+1,355),(u+6,316),(u+12,335),(u+27,335)],'#b0dacf',4)
    d.rectangle(p(1,389,672,504),fill='#245756')
    for v in (394,401,492,499):line([(1,v),(672,v)],'#b18652',2.5)
    for i in range(8):
        u=43+i*84; v=447
        for h,c in ((47,'#d7b176'),(42,'#49796d'),(31,'#0e4948'),(22,'#ce9451'),(12,'#f6e8b8'),(6,'#1d5252')):
            d.polygon([p(u-h,v),p(u,v-.9*h),p(u+h,v),p(u,v+.9*h)],fill=c)
        for s in (-1,1):line([(u-12,v),(u,v+10*s),(u+12,v)],'#e8cc93',2)
    # A public information case with individual papers/pins. No patient data.
    d.rectangle(p(690,196,1020,507),fill='#9e7a52')
    d.rectangle(p(690,196,1020,250),fill='#135254')
    text('ИТТИЛООТ',(721,208,989,237),'#fffbe2',6)
    for x,y,w,h,paper in ((698,257,94,113,'#f6ebd0'),(802,254,98,145,'#f2e9d8'),(909,265,102,119,'#e0f1e6'),(699,376,89,122,'#f3ecd7'),(797,398,103,99,'#eee9d3'),(911,391,95,106,'#f8f4e9')):
        d.rectangle(p(x+2,y+3,x+w+2,y+h+3),fill='#63503c')
        d.rectangle(p(x,y,x+w,y+h),fill=paper)
        d.rectangle(p(x+6,y+12,x+w-19,y+18),fill=rng.choice(('#995a39','#287062','#244847')))
        for yy in range(y+24,y+h-11,6):
            if rng.random()>.086:line([(x+7,yy),(x+w-rng.randint(7,21),yy)],'#917d65',1.1)
        d.ellipse(p(x+w*.5-2.5,y+2,x+w*.5+2.5,y+7),fill='#6a3327')
    return np.asarray(im.resize((1024,512),Image.Resampling.LANCZOS),dtype='f')

def _textures():
    # One tiled luminance field per family + paint tint and contact AO in COLOR_0.
    rng=np.random.default_rng(8724)
    def tex(a,name,mode='sRGB',quality=81):
        path=Path(tmp)/(name+'.jpg')
        img=Image.fromarray(np.clip(a,0,255).astype('uint8')).convert('RGB')
        img.save(path,quality=quality,subsampling=2 if name=='Facade_runoff' else 0,optimize=True)
        t=bpy.data.images.load(str(path),check_existing=False)
        t.name='OROM_hospital_'+name; t.colorspace_settings.name=mode
        t.pack()
        return t
    def normal(h,strength):
        dx=np.roll(h,1,axis=1)-np.roll(h,-1,axis=1)
        dy=np.roll(h,-1,axis=0)-np.roll(h,1,axis=0)
        d=np.stack((strength*dx,strength*dy,np.ones_like(h)),axis=2)
        d/=np.sqrt(np.sum(d*d,axis=2,keepdims=True))
        return 127.5+127.5*d
    output={}
    with tempfile.TemporaryDirectory(prefix='orom_hospital_') as tmp:
        for k,n in ((M,512),(T,512),(R,448)):
            def N(a,b=None):return _hashnoise(rng,n,a,b or a)
            y,x=np.mgrid[0:n,0:n]/n
            grains=rng.normal(size=(n,n)); warp=N(9,5)
            if k==M:
                # Multi-frequency trowel marks, grains and gravity streaking.
                dust=N(4)*6+N(10)*4.4+N(27)*3+N(91)*3.6+N(9,57)*2.8
                torn=N(88,5)*3+N(190,12)*1.7
                pits=np.clip(grains-1.33,0,1)*19
                bands=N(5,4)+.36*N(12,22)+.18*N(71,51)
                lime=np.clip((bands+.55)*4,0,1)
                raw=232+dust+torn+lime*5+grains*6-pits
                rgb=np.stack([raw+1,raw,raw-1.4*(1-lime)],axis=2)
                h=.43*N(110)+.6*N(44)+.44*lime+grains*.23-pits*.03
                bump=normal(h,.21)
            elif k==T:
                # Wood grain, differently scaled longitudinal fibres, small knots.
                u=x+.008*warp+.004*N(11,4)+.011*N(4,3)
                for cx,cy in ((.55,.47),(.17,.78),(.77,.22)):
                    d=np.hypot(x-cx,.43*(y-cy))
                    u+=.65*(x-cx)*np.exp(-d*d/.0015)
                ring=.5+.5*np.cos(2*pi*(u*29+.26*np.sin(2*pi*7*u)))
                pore=ring**8
                coarse=N(14,3)*8+N(43,4)*5+N(117,11)*6+N(310,22)*5
                raw=235+coarse*1.20+grains*2.7-pore*21-3*ring
                rgb=np.stack([raw+2,raw-1,raw-3],axis=2)
                h=coarse/29-.4*pore+grains*.09; bump=normal(h,.175)
            else:
                patina=N(4)*.57+N(16)*.23+N(77)*.26+N(144,17)*.42+grains*.18
                streak=N(41,3)+.52*N(119,4)+.6*N(17,7)
                rust=np.clip((patina-1.14)*1.38,0,1)
                # Five independent sheet widths share one painted-metal chart.
                # Gather oxidation beside folds and at the lower sheared edge.
                # UV frequencies are derived from span, not the building position.
                distance=np.abs((x*5+.5)%1-.5)
                ix=np.clip((((y-.85)*7)+.05*patina),0,1)**1.6
                rill=np.exp(-distance*22)*(.7+.11*streak)+.29*ix
                wash=np.clip(.42*streak+.7*patina-1.0,0,1)
                edge=np.clip((y-.923)*19+.22*patina+.15*streak,0,1)
                rust=np.clip(.6*rust+.45*edge+.23*rill+.26*wash,0,1)
                raw=237+14*patina+7*streak+grains*2.2-12*rust-27*rill+5*wash-11*edge
                rgb=np.stack([raw+rust*3,raw-15*rust,raw-22*rust],axis=2)
                h=.45*patina+.16*streak+.7*rust; bump=normal(h,.143)
            output[k]=(tex(rgb,k+'_Tint'),tex(bump,k+'_N','Non-Color',74))
        coat=Image.fromarray(np.clip(_render_coat(),0,255).astype("uint8")).resize((1920,1248),Image.Resampling.LANCZOS)
        output[E]=(tex(np.asarray(coat),'Facade_runoff',quality=80),output[M][1])
        sign=_ceramic()
        output[S]=(tex(sign,'Hospital_Enamel',quality=91),None)
    return output
def _materials():
    tx=_textures(); ret={}
    for k,rough,metal in ((M,.87,0),(E,.84,0),(T,.535,.015),(R,.48,.39),(S,.325,.24),(G,.175,.03)):
        mat=bpy.data.materials.new('OROM.HOSPITAL.EXT.'+k); mat.use_nodes=True
        nodes=mat.node_tree.nodes; links=mat.node_tree.links
        p=nodes.get('Principled BSDF'); p.inputs['Roughness'].default_value=rough; p.inputs['Metallic'].default_value=metal
        if k==G:
            p.inputs['Base Color'].default_value=(.112,.286,.298,1.)
            p.inputs['Alpha'].default_value=.31
            if hasattr(mat,'surface_render_method'):mat.surface_render_method='BLENDED'
            p.inputs['IOR'].default_value=1.49
            mat.use_backface_culling=False
        else:
            col=nodes.new('ShaderNodeTexImage'); col.image=tx[k][0]; col.location=(-710,190); out=col.outputs['Color']
            if k!=S:
                vc=nodes.new('ShaderNodeVertexColor'); vc.layer_name='Tint'; vc.location=(-690,410)
                multiply=nodes.new('ShaderNodeMix'); multiply.data_type='RGBA'; multiply.blend_type='MULTIPLY'
                multiply.inputs[0].default_value=1.; multiply.location=(-300,240)
                links.new(vc.outputs['Color'],multiply.inputs[6]); links.new(out,multiply.inputs[7]); out=multiply.outputs[2]
                n=nodes.new('ShaderNodeTexImage'); n.image=tx[k][1]; n.location=(-720,-235)
                nm=nodes.new('ShaderNodeNormalMap'); nm.inputs['Strength'].default_value=1.
                nm.location=(-290,-185); links.new(n.outputs['Color'],nm.inputs['Color']); links.new(nm.outputs['Normal'],p.inputs['Normal'])
            links.new(out,p.inputs['Base Color']); mat.use_backface_culling=True
        ret[k]=mat
    return ret

@lru_cache(None)
def color(s):
    v=[int(s[i:i+2],16)/255 for i in (0,2,4)]
    return [((x+.055)/1.055)**2.4 if x>.04045 else x/12.92 for x in v]

class Builder:
    """Collect split faces by draw material, keeping both entrance leaves movable."""
    def __init__(self):
        self.objects=defaultdict(lambda:[[],[],[],[]])
        # Occupancy is kept per rigid part so the jamb cannot erase a moveable
        # door's reverse faces. Only strictly buried polygons are removed.
        self.solids=defaultdict(list)
        self.xf=Matrix.Identity(4); self.coat=None; self.part='Shell'; self.origins={}; self.rng=random.Random(877)
    def at(self,x=0,y=0,z=0,ang=0):
        self.xf=Matrix.Translation((x,y,z))@Matrix.Rotation(ang,4,'Z')
    def face(self,k,c,verts,shade=1.,axis=None,uv=None):
        if k==M and self.coat is not None and max(v[1] for v in verts)<.001 and min(v[2] for v in verts)>=.41 and max(v[2] for v in verts)<=4.05:
            # Unbroken facade-space atlas. Trim sides are left on the tiled
            # mineral material to avoid a singular tangent basis.
            normal=(Vector(verts[1])-Vector(verts[0])).cross(Vector(verts[2])-Vector(verts[0]))
            if abs(normal.y)>1e-7:
                k=E; row=self.coat
                uv=[(v[0]/16.20+.5 if row<2 else v[0]/19.20+.25+.5*(row-2),
                     1-(min(row,2)+(3.48-v[2])/3.56)/3) for v in verts]
        vs,fs,uvs,cs=self.objects[(self.part,k)]
        n=len(vs); fv=[Vector(v) for v in verts]; nf=len(fv)
        if uv is None:
            normal=(fv[1]-fv[0]).cross(fv[2]-fv[0])
            i=max(range(3),key=lambda i:abs(normal[i]))
            a,b=((1,2),(0,2),(0,1))[i]
            if axis==a: a,b=b,a
            du,dv={M:(1.73,1.73),T:(.72,2.5),R:(1.9,3.7)}.get(k,(1.,1.))
            uv=[(v[a]/du,v[b]/dv) for v in fv]
        if type(shade) not in (list,tuple):shade=[shade]*nf
        col=color(c)
        for q in range(nf):
            vs.append(tuple(self.xf@fv[q])); cs.append((*[min(1.,d*shade[q]) for d in col],1.))
        fs.append(tuple(range(n,n+nf)));uvs.extend(uv)
    def block(self,c,size):
        # Only submit axis-aligned transformed bodies. Pitched roof, braces
        # and pre-opened leaves are retained, even where partially inset.
        if self.part!='Shell':return
        xf=self.xf
        cc=xf@Vector(c)
        extent=[sum(abs(xf[i][j])*size[j]*.5 for j in range(3)) for i in range(3)]
        if abs(extent[0]*extent[1]*extent[2]*8-size[0]*size[1]*size[2])>1e-6:return
        self.solids[self.part].append((*[cc[j]-extent[j] for j in range(3)],
                                        *[-cc[j]-extent[j] for j in range(3)]))
    def box(self,k,c,center,size,shade=1.,xf=None,skip=()):
        if xf is None:self.block(center,size)
        cx,cy,cz=center; dx,dy,dz=[d*.5 for d in size]
        P=[(cx+dx*x,cy+dy*y,cz+dz*z) for z in (-1,1) for y in (-1,1) for x in (-1,1)]
        if xf is not None:P=[xf@Vector(v) for v in P]
        axis=max(range(3),key=lambda i:size[i]) if k in (T,R) else None
        for d,f in enumerate(((0,1,5,4),(3,2,6,7),(2,0,4,6),(1,3,7,5),(4,5,7,6),(2,3,1,0))):
            if d in skip:continue
            brightness=[shade[j//4] for j in f] if type(shade) in (tuple,list) else shade
            self.face(k,c,[P[i] for i in f],brightness,axis)
    def panel(self,k,c,x,y,z,w,d,h,b,shade=1.):
        """Front-bevelled plate. y: front face."""
        def rect(a,t):return [(x+u*(w*.5-a),t,z+v*(h*.5-a)) for u,v in ((-1,-1),(1,-1),(1,1),(-1,1))]
        f=rect(b,y); e=rect(0,y+b); r=rect(0,y+d);axis=2 if h>w else 0
        self.face(k,c,f,shade,axis);self.face(k,c,r[::-1],shade,axis)
        for i in range(4):
            j=(i+1)%4
            self.face(k,c,[f[i],e[i],e[j],f[j]],shade,axis)
            self.face(k,c,[e[i],r[i],r[j],e[j]],shade,axis)
    def beam(self,k,c,start,end,width,depth,shade=1.):
        a=Vector(start); v=Vector(end)-a
        rot=v.to_track_quat('Z','Y').to_matrix().to_4x4()
        self.box(k,c,(0,0,0),(width,depth,v.length),shade,Matrix.Translation(a+v*.5)@rot)
    def tube(self,k,c,a,b,r,sides=8,shade=1.,caps=True):
        a=Vector(a);b=Vector(b);v=(b-a).normalized()
        X=v.orthogonal().normalized()*r;Y=v.cross(X)
        rim=[X*cos(2*pi*i/sides)+Y*sin(2*pi*i/sides) for i in range(sides)]
        lo=[a+p for p in rim]; hi=[b+p for p in rim]
        for i in range(sides):
            j=(i+1)%sides;self.face(k,c,[lo[i],lo[j],hi[j],hi[i]],shade)
        if caps:
            for i in range(1,sides-1):
                self.face(k,c,[lo[0],lo[i+1],lo[i]],shade)
                self.face(k,c,[hi[0],hi[i],hi[i+1]],shade)
    def finish(self):
        mats=_materials(); obs=[]
        for (part,k),(vs,fs,uvs,cs) in self.objects.items():
            if self.solids.get(part) and k not in (S,G):
                solids=np.asarray(self.solids[part],dtype='f')
                # Faces in this builder never share vertices before export.
                vs=np.asarray(vs,dtype='f'); starts=np.array([face[0] for face in fs])
                span=np.column_stack((np.minimum.reduceat(vs,starts,axis=0),
                                     -np.maximum.reduceat(vs,starts,axis=0)))
                # Strict 0.15 mm inset avoids erasing flush caps/trim or faces
                # that happen to share only one side with an adjacent solid.
                keep=[]
                for idx in range(0,len(fs),256):
                    chunk=span[idx:idx+256]
                    m=chunk[:,None,0]>solids[:,0]+.00015
                    for j in (3,2,5,1,4):m&=chunk[:,None,j]>solids[:,j]+.00015
                    keep.extend((~m.any(axis=1)).tolist())
                use=np.repeat(keep,[len(face) for face in fs])
                vs=vs[use];uvs=np.asarray(uvs)[use];cs=np.asarray(cs)[use]
                cnt=0; fs2=[]
                for face,visible in zip(fs,keep):
                    if visible:fs2.append(tuple(range(cnt,cnt+len(face))));cnt+=len(face)
                fs=fs2
            name='EXT_'+part+'_'+k
            origin=Vector(self.origins.get(part,(0,0,0)))
            mesh=bpy.data.meshes.new(name)
            if origin.length:vs=[tuple(Vector(v)-origin) for v in vs]
            mesh.from_pydata(vs,[],fs); mesh.update()
            u=mesh.uv_layers.new(name='UVMap'); u.data.foreach_set('uv',np.asarray(uvs,dtype='f').ravel())
            if k not in (S,G):
                a=mesh.color_attributes.new(name='Tint',type='BYTE_COLOR',domain='POINT')
                a.data.foreach_set('color',np.asarray(cs,dtype='f').ravel())
                mesh.color_attributes.active_color=a
                mesh.color_attributes.render_color_index=0
            mesh.materials.append(mats[k])
            ob=bpy.data.objects.new(name,mesh);ob.location=origin
            bpy.context.collection.objects.link(ob)
            obs.append(ob)
        return obs


def _plate(b,x,y,z,w,h,box):
    l,t,r,d=box
    b.face(S,'ffffff',[(x-w/2,y,z-h/2),(x+w/2,y,z-h/2),(x+w/2,y,z+h/2),(x-w/2,y,z+h/2)],
           uv=[(l/1024,1-d/512),(r/1024,1-d/512),(r/1024,1-t/512),(l/1024,1-t/512)])


def _stone(b,left,right,end):
    """Staggered, hand-dressed local gneiss. Short returns into a dark bed
    make each joint readable at an oblique angle, even when AO is disabled."""
    f=b.face; q=b.box; rng=b.rng
    f(M,'736e5f',[(left,0,-.09),(right,0,-.09),(right,0,.532),(left,0,.532)],[.53,.53,.86,.86])
    for j,(lo,hi) in enumerate(((-.092,.205),(.205,.504))):
        a=left
        while a<right-.002:
            c=rng.choice(('a69d8d','b1a38b','9d9a87','bdb29b','b8b2a3','a39780','b7aa97','847e70','aaa793'))
            span=rng.uniform(.44,.93)
            if right-a-span<.242:span=right-a
            z=lo+.005; h=hi-.005; t=a+span
            d=-rng.uniform(.033,.053); bias=rng.uniform(-.008,.009)
            back=[(a+.004,-.0008,z),(t-.004,-.0008,z),(t-.004,-.0008,h),(a+.004,-.0008,h)]
            edge=[(x+rng.uniform(.012,.026)*(-1 if i in (1,2) else 1),
                   d+(bias if i in (0,3) else 0),v+rng.uniform(.011,.023)*(1 if i<2 else -1))
                  for i,(x,y,v) in enumerate(back)]
            tint=rng.uniform(.89,1.04)*(.81 if j==0 else 1)
            f(M,c,edge,[tint*.79,tint*.81,tint,tint*.98])
            for i in range(4):
                f(M,c,[edge[i],back[i],back[(i+1)%4],edge[(i+1)%4]],tint*(.64,.79,1.09,.85)[i])
            a=t
    u=(left+right)/2; w=right-left
    q(M,'928774',(u,-.027,.510),(w+(-.010 if end else .118),.064,.044),.90,skip=(1,4))
    q(M,'d5c6aa',(u,-.031,.552),(w+(-.032 if end else .156),.094,.065),(.89,1.),skip=(1,))
    q(T,'46786d',(u,-.009,.613),(w+(-.010 if end else .046),.028,.058),.93,skip=(1,5))

def _window(b,x,r,row):
    """Deep cutouts, stone drip sills, split high lights, metal casements
    and operable upper sashes, all open through to the actual interior."""
    q=b.box; f=b.face; w=2*r
    for s in (-1,1):
        u=x+s*r; v=[(u,0,.98),(u,.32,.98),(u,.32,2.83),(u,0,2.83)]
        f(M,'f4e8d0',v if s<0 else v[::-1],[.92,.85,.71,.76])
    f(M,'dac9ae',[(x-r,0,2.83),(x-r,.32,2.83),(x+r,.32,2.83),(x+r,0,2.83)],.78)
    f(M,SAND,[(x-r,0,.98),(x+r,0,.98),(x+r,.32,.98),(x-r,.32,.98)],.97)
    q(M,'a59981',(x,-.052,.90),(w+.152,.105,.046),.89,skip=(1,4))
    b.panel(M,'d9cfb9',x,-.144,.947,w+.275,.186,.079,.011,.98)
    q(M,'d6ceba',(x,.054,.995),(w+.009,.107,.042),.92,skip=(2,3,5))
    q(T,'caaf86',(x,.235,1.001),(w+.103,.280,.054),.94,skip=(0,5))
    q(T,'936f4c',(x,.363,.985),(w+.116,.038,.020),.86,skip=(0,4))
    for s in (-1,1):
        # Shadow bead, recessed ivory metal and external dark gasket.
        u=x+s*(r+.047)
        q(M,'e5d8bc',(u,-.016,1.911),(.096,.042,1.84),.965,skip=(1,4,5))
        q(T,'337067',(x+s*(r-.022),.026,1.907),(.046,.080,1.842),.88,skip=(1,4,5))
        q(R,'ede7d7',(x+s*(r-.074),.115,1.904),(.110,.138,1.838),.96,skip=(2 if s<0 else 3,4,5))
        q(R,'2a514f',(x+s*(r-.128),.128,1.913),(.019,.088,1.619),.92,skip=(2 if s<0 else 3,4,5))
    q(M,'e2d6bd',(x,-.04,2.865),(w+.238,.096,.081),.95,skip=(1,))
    q(R,'618a7d',(x,-.049,2.919),(w+.309,.124,.033),.93,skip=(1,))
    # Glazed area is one plane; mullions completely conceal its margins.
    f(G,'ffffff',[(x-r+.109,.132,1.066),(x+r-.109,.132,1.066),(x+r-.109,.132,2.767),(x-r+.109,.132,2.767)])
    for z,h in ((1.067,.098),(2.32,.096),(2.768,.111)):
        q(R,'efeadd',(x,.114,z),(w-.20,.143,h),.995,skip=(2,3))
        q(T,'32675f',(x,.039,z),(w-.075,.029,.021),.93,skip=(1,2,3))
    for z in (1.12,2.267,2.373,2.709):
        q(R,'305350',(x,.133,z),(w-.243,.067,.017),.90,skip=(2,3))
    q(R,'e4e3d8',(x,.111,1.69),(.104,.14,1.18),.94,skip=(4,5))
    q(R,'34615c',(x,.06,1.684),(.024,.063,1.164),1.,skip=(1,4,5))
    # Off-centred narrow opening vents, in alternating handed pairs.
    j=1 if x<0 else -1
    q(R,'dbdece',(x+j*(r*.334),.121,2.539),(.054,.094,.379),.95,skip=(4,5))
    for s in (-1,1):
        q(R,'305654',(x+s*.056,.121,1.696),(.02,.080,1.153),.9,skip=(4,5))
        q(R,'8e9586',(x+s*(r-.080),.044,1.896),(.037,.039,.099),.95,skip=(1,))
    q(R,'778580',(x+j*.027,.205,1.594),(.034,.052,.109),.93,skip=(0,))
    q(R,'d5c8a5',(x+j*.066,.226,1.612),(.119,.031,.032),.95)

def _wall(b,row):
    x,y,ang,w,cs,r=FACADES[row]; a=w/2
    b.at(x,y,0,ang); q=b.box; f=b.face; south=row==0
    spans=[(-a,-1.14),(1.14,a)] if south else [(-a,a)]
    for lo,hi in spans:_stone(b,lo,hi,row>=2)
    for inside in (False,True):
        d=.32 if inside else 0.; b.coat=None if inside else row
        def rect(l,h,z1,z2,lower=.994,upper=1,ink=None):
            if l>=h: return
            p=[(l,d,z1),(h,d,z1),(h,d,z2),(l,d,z2)]
            vv=[lower,lower,upper,upper]
            f(M,ink or (IVORY if inside else WALL),p[::-1] if inside else p,vv[::-1] if inside else vv)
        for l,h in spans:
            l=max(l,-a+d); h=min(h,a-d); u=l
            rect(l,h,.155 if inside else .532,.98,.86 if inside else .975,.997)
            for c in cs:
                if c<=l or c>=h:continue
                rect(u,c-r,.98,2.83,.993,.975); u=c+r
            rect(u,h,.98,2.83,.993,.975)
            rect(l,h,2.83,3.253 if inside else 3.346,.975,.84)
        if south:rect(-1.14,1.14,2.59,3.253 if inside else 3.346,.78,.86)
    b.coat=None
    for l,h in spans:
        u=l
        for c in cs:
            if c<=l or c>=h:continue
            b.block(((c-r+u)/2,.16,1.724),(c-r-u,.32,3.12))
            b.block((c,.16,.561),(2*r,.32,.82))
            b.block((c,.16,3.072),(2*r,.32,.48))
            u=c+r
        b.block(((h+u)*.5,.16,1.724),(h-u,.32,3.12))
    for c in cs:_window(b,c,r,row)
    # Slim limestone corner keys below a continuous jade eaves reveal.
    for s in (-1,1):
        for j in range(6):
            t=.185 if (row<2)==(j%2==1) else .234
            q(M,'eddebf',(s*(a-t/2+(.0305 if row<2 else -.0045)),-.013,.832+j*.38),(t,.035,.375),(.94,.99),skip=(1,))
    q(M,'e2d6bb',(0,-.028,3.056),(w+(.127 if row<2 else -.015),.071,.105),.96,skip=(1,))
    q(T,'46746d',(0,-.034,3.139),(w+(.147 if row<2 else -.011),.079,.073),.88,skip=(1,4))
    q(T,'b8804e',(0,-.049,3.197),(w+(.197 if row<2 else -.001),.099,.058),.84,skip=(1,4))
    q(T,'493626',(0,-.072,3.255),(w+(.287 if row<2 else .001),.143,.075),.83,skip=(1,4))


def _roof(b):
    """Four fields of individually cut standing seams meeting at a
    roll-capped hip. Sheet UVs retain their longitudinal rain direction."""
    f=b.face; q=b.box; rng=b.rng; low=3.41; high=5.05
    q(T,'6d4b32',(0,0,3.335),(16.88,10.26,.118),.85,skip=(4,))
    for row,ang in enumerate((0,pi,-pi/2,pi/2)):
        b.at(0,0,0,ang)
        # A local eave at y=-d, going up to a line or a single point at y=-g.
        a,d,c,g=(8.46,5.15,4.05,0.) if row<2 else (5.15,8.46,0.,4.05)
        run=d-g
        def hp(u):return max(0.,min(1.,(a-abs(u))/(a-c)))
        def point(u,t,zoff=0.):return (u,-d+run*t,low+(high-low)*t+zoff)
        xx=[-a+(a-c)*j/10 for j in range(10)]+[-c+2*c*j/18 for j in range(18)]*(c>0)+[c+(a-c)*j/10 for j in range(11)]
        for j,(u,v) in enumerate(zip(xx,xx[1:])):
            h=hp(u); k=hp(v); base=(j+row)/5.
            p=[point(u,0),point(v,0)]; uv=[(base,.008),(base+.2,.008)]
            if k>.00001:p.append(point(v,k)); uv.append((base+.2,.008+.986*k))
            if h>.00001:p.append(point(u,h)); uv.append((base,.008+.986*h))
            tone=rng.choice(('365c5f','385e60','3b6061','406364','385c5d','426361','375959'))
            f(R,tone,p,[.92,.915]+[1.0]*(len(p)-2),uv=uv)
            if j==0:continue
            section=((- .016,-.001),(-.006,.030),(.006,.030),(.016,-.001))
            for ix,((dx,dz),(dx1,dz1)) in enumerate(zip(section,section[1:])):
                lo=point(u+dx,0,dz); hi=point(u+dx,hp(u+dx),dz)
                lo1=point(u+dx1,0,dz1); hi1=point(u+dx1,hp(u+dx1),dz1)
                f(R,'75908a' if ix==1 else '264a50',[lo,lo1,hi1,hi],.98)
        # Boxed rake, warm underside lip, tight folded eaves and half gutter.
        q(T,'755136',(0,-d+.054,3.329),(2*a+(.003 if row<2 else -.219),.111,.155),.87,skip=(1,4))
        q(T,'ba8952',(0,-d+.022,3.268),(2*a+(.023 if row<2 else -.111),.067,.032),.91,skip=(1,))
        q(R,'2d4b52',(0,-d+.003,3.383),(2*a+(.045 if row<2 else -.057),.051,.062),.99,skip=(1,))
        if row<2:
            # Tapered metal rain channel. Rolled bead catches the sun.
            q(R,'43585a',(0,-d-.054,3.263),(2*a-.015,.146,.039),.88)
            q(R,'556f72',(0,-d-.115,3.319),(2*a-.006,.029,.111),.94)
            q(R,'94a39e',(0,-d-.130,3.367),(2*a+.016,.026,.026))
            for j in range(14):
                q(R,'344e53',((j-6.5)*1.236,-d-.059,3.292),(.043,.174,.113),.84,skip=(1,))
            for s in (-1,1):
                x=s*7.64
                points=((x,-5.204,3.265),(x,-5.204,3.103),(x,-4.801,2.804),(x,-4.801,.231),(x,-4.98,.109))
                for j in range(4):
                    b.tube(R,'788885',points[j],points[j+1],.053 if j<3 else .059,8,.9,caps=(j==3))
                for h in (.68,1.57,2.68):
                    b.tube(R,'385356',(x,-4.801,h-.017),(x,-4.801,h+.017),.062,8,.89,caps=False)
                    q(R,'596764',(x,-4.746,h),(.124,.059,.036),.88,skip=(1,))
                b.tube(R,'475f60',(x,-5.204,3.263),(x,-5.204,3.174),.073,8,.92)
                b.tube(R,'27373a',(x,-4.98,.109),(x,-4.984,.106),.048,8,.74)
        # Narrow spaced rafter ends beneath the overhang, not billboard trim.
        n=14 if row<2 else 8
        for j in range(n):
            u=(j-(n-1)/2)*(2*a-.8)/n
            q(T,'96613a',(u,-d+.258,3.241),(.075,.344,.072),.87,skip=(1,4))
    b.at()
    for s in (-1,1):
        for t in (-1,1):
            b.tube(R,'446b69',(s*8.46,t*5.15,3.419),(s*4.05,0,5.051),.065,8,.96)
    b.tube(R,'527571',(-4.073,0,5.05),(4.073,0,5.05),.070,10)
    # Quiet service cap over the rear slope, below the ridge silhouette.
    for x in (-5.15,4.34):
        y=2.36; h=high-1.64*abs(y)/5.15
        tr=Matrix.Translation((x,y,h+.023))@Matrix.Rotation(-atan2(1.64,5.15),4,'X')
        q(R,'496b69',(0,0,0),(.64,.62,.038),.88,tr)
        q(R,'405d5f',(x,y,h+.138),(.46,.44,.493),.95,skip=(4,5))
        for i in range(3):q(R,'6b817b',(x,y,h+.256+i*.066),(.53,.52,.034),.96)
        q(R,'385757',(x,y,h+.421),(.609,.597,.071),.98)


def _door(b):
    """Two full-height pre-opened leaves, with genuine hinges as origins.
    In scene space the full 2.10 metre corridor still clears the jambs."""
    q=b.box; f=b.face
    q(M,'c8bb9e',(0,-4.54,.163),(2.284,.324,.034),.95,skip=(2,3,5))
    for s in (-1,1):
        q(R,'215650',(s*1.095,-4.537,1.386),(.09,.33,2.412),.91,skip=(4,5,3 if s>0 else 2))
        q(R,'347b70',(s*1.124,-4.734,1.387),(.149,.073,2.414),.98,skip=(1,4,5))
        q(T,'bf8b52',(s*1.223,-4.723,1.391),(.054,.068,2.418),.95,skip=(1,4,5))
        q(T,'528a7f',(s*1.125,-4.372,1.386),(.144,.041,2.409),.93,skip=(0,4,5))
        q(R,'a49c85',(s*1.138,-4.738,.296),(.171,.083,.221),.87,skip=(1,5))
    q(R,'204d48',(0,-4.534,2.541),(2.286,.342,.102),.94,skip=(2,3,4))
    q(T,'a3683a',(0,-4.719,2.608),(2.568,.109,.112),.89,skip=(1,))
    q(R,'3e786c',(0,-4.36,2.559),(2.409,.072,.124),.94,skip=(0,))
    for s in (-1,1):
        b.part='Door_'+('West' if s<0 else 'East')
        orig=(s*1.10,-4.77,.188); b.origins[b.part]=orig
        b.at(*orig,ang=s*radians(104))
        cc=-s*.54
        for x in (cc-.493,cc+.493):
            q(T,'225d56',(x,0,1.145),(.094,.088,2.29),(.875,.99))
            q(R,'4e867a',(x,-.043,1.149),(.066,.019,2.253),.93,skip=(1,))
        for z,h in ((.117,.234),(.944,.077),(2.223,.134)):
            q(T,'30675f',(cc,0,z),(.908,.088,h),.99,skip=(2,3))
        for side in (-1,1):
            q(R,'9a9b8d',(cc,side*.048,.113),(.91,.011,.157),.92,skip=(1 if side<0 else 0,))
            q(R,'88aba3',(cc,side*.042,2.192),(.886,.012,.032),.95,skip=(1 if side<0 else 0,))
        for u in (cc-.437,cc+.437):
            q(R,'203f40',(u,.001,1.193),(.024,.054,1.965),.94,skip=(4,5))
        for z in (.235,2.157):
            q(R,'1e4142',(cc,0,z),(.887,.053,.024),.88,skip=(2,3))
        f(G,'ffffff',[(cc-.445,.002,.22),(cc+.445,.002,.22),(cc+.445,.002,2.168),(cc-.445,.002,2.168)])
        # Matching safety graphics on both sides of the glass.
        for side in (-1,1):
            z=1.276; y=side*.008; u=cc-.427; v=cc+.427
            strip=[(u,y,z-.05),(v,y,z-.05),(v,y,z+.05),(u,y,z+.05)]
            uv=[(.003,.267),(.655,.267),(.655,.431),(.003,.431)]
            f(S,'ffffff',strip if side<0 else strip[::-1],uv=uv if side<0 else uv[::-1])
            x=-s*.989
            # Satin metal push/pull bars with mounting escutcheons.
            for z in (.816,1.233):
                b.tube(R,'bbac89',(x,.045*side,z),(x,.060*side,z),.034,8,.98)
                b.tube(R,'9e9c83',(x,.055*side,z),(x,.124*side,z),.018,8,.97,caps=False)
            b.tube(R,'d4c49e',(x,.122*side,.798),(x,.122*side,1.251),.022,9)
        for z in (.286,1.078,1.948):
            b.tube(R,'879997',(0,0,z),(0,0,z+.159),.023,8,.96)
    b.at(); b.part='Shell'

def _approach(b):
    """A wheelchair approach with a handrail return, individual coping
    joints, contrasting edge tiles and flagstones carried into the lobby."""
    f=b.face; q=b.box
    q(M,'817d6c',(0,-5.251,.022),(4.474,1.098,.283),(.74,.91),skip=(1,5))
    for i in range(8):
        x=(i-3.5)*4.5/8
        for j in range(2):
            y=-4.7-(j+.5)*.55
            col=b.rng.choice(('c6bcaa','cdc3ae','d3c9b9','bab39e','c0b9ab'))
            shade=.93+.043*j-(.123 if abs(x)>1.6 else 0)
            q(M,col,(x,y,.154),(4.5/8-.004,.546,.052),shade,skip=(5,))
    q(R,'827c69',(0,-4.765,.182),(2.085,.093,.005),.87,skip=(5,))
    def H(y):return (y+7.8)*.09
    def prism(x0,x1,lo,hi,col):
        a=-7.8; c=-5.80
        u=[(x0,a,lo),(x1,a,lo),(x1,c,lo),(x0,c,lo)]
        v=[(x0,a,hi),(x1,a,hi),(x1,c,hi+.18),(x0,c,hi+.18)]
        f(M,col,v,.94); f(M,col,u[::-1],.68)
        for i in range(4):
            f(M,col,[v[i],u[i],u[(i+1)%4],v[(i+1)%4]],.85)
    prism(-1.10,1.10,-.091,-.013,'797564')
    for j in range(5):
        for i in range(4):
            x0=-1.1+i*.55+.002; x1=x0+.546
            a=-7.8+j*.4+.002; y=a+.396
            z=H(a); h=H(y)
            col=b.rng.choice(('cbbfac','c0b6a2','c7c0af','cfc8b4'))
            v=[(x0,a,z),(x1,a,z),(x1,y,h),(x0,y,h)]
            f(M,col,v,[.98,.97,.98,.97] if i in(1,2) else [.89,.93,.91,.90])
            for k in range(4):
                u=v[k]; d=v[(k+1)%4]
                f(M,col,[u,(u[0],u[1],u[2]-.016),(d[0],d[1],d[2]-.016),d],.84)
    for s in (-1,1):
        x=s*1.16
        prism(x-.060,x+.060,-.082,.069,'a39374')
        for j in range(5):
            y=-7.8+j*.4+.009
            u=s*1.022
            f(M,'ddac54',[(u-.041,y,H(y)+.002),(u+.041,y,H(y)+.002),
                         (u+.041,y+.383,H(y+.383)+.002),(u-.041,y+.383,H(y+.383)+.002)],.9)
        for y in (-7.578,-6.784,-5.994):
            z=H(y)
            q(R,'315656',(x,y,z+.083),(.104,.137,.034),.92)
            b.tube(R,'487676',(x,y,z+.095),(x,y,z+.912),.023,8,.97,caps=False)
            b.tube(R,'839895',(x,y,z+.095),(x,y,z+.16),.033,8,.98,caps=False)
        for h,r,c in ((.536,.016,'51807a'),(.91,.026,'9fac9e')):
            lo=-7.72; hi=-5.86
            b.tube(R,c,(x,lo,H(lo)+h),(x,hi,H(hi)+h),r,10,.99)
            if h>.8:
                for y,sign in ((lo,1),(hi,-1)):
                    end=y+.054*sign; stop=y+.14*sign
                    z=H(y)+h
                    b.tube(R,c,(x,y,z),(x,y,z-.061),r,8,.96,caps=False)
                    b.tube(R,c,(x,y,z-.061),(x,end,z-.117),r,8,.96,caps=False)
                    b.tube(R,c,(x,end,z-.117),(x,stop,z-.117),r,8,.96,caps=False)

def _canopy(b):
    """Clipped, layered rain shelter. Warm, ventilated timber soffit,
    stone footings and enameled steel corners, independent of the hip."""
    q=b.box; f=b.face
    def ledge(k,col,a,start,end,cut,z0,z1,shade=1):
        xy=[(-a+cut,start),(a-cut,start),(a,start+cut),(a,end),(-a,end),(-a,start+cut)]
        lo=[(u,v,z0) for u,v in xy]; hi=[(u,v,z1) for u,v in xy]
        for j in range(1,5):
            f(k,col,[hi[0],hi[j],hi[j+1]],shade)
            f(k,col,[lo[0],lo[j+1],lo[j]],shade*.89)
        for i in range(6):
            j=(i+1)%6
            f(k,col,[lo[i],lo[j],hi[j],hi[i]],[shade*.86,shade*.86,shade,shade])
    for s in (-1,1):
        x=2.02*s; y=-5.60
        q(M,'938874',(x,y,.258),(.34,.34,.156),(.85,.95),skip=(4,5))
        q(M,'d3c9b5',(x,y,.381),(.338,.338,.097),.95,skip=(5,))
        q(R,'255556',(x,y,.476),(.270,.270,.097),.93,skip=(4,5))
        q(T,'ba8554',(x,y,1.569),(.243,.243,2.11),(.84,.98),skip=(4,5))
        for i in range(4):
            b.at(x,y,0,i*pi/2)
            q(R,'2e6d65',(0,-.121,1.571),(.132,.017,2.108),.96,skip=(1,4,5))
            for k in (-1,1):
                q(T,'885832',(k*.085,-.124,1.569),(.017,.017,2.103),.89,skip=(1,4,5))
        b.at()
        for z,w,h,c in ((.534,.268,.051,'85a497'),(2.561,.266,.051,'89a798'),(2.635,.284,.109,'214c4e'),(2.731,.334,.094,'45786d'),(2.809,.394,.071,'d1b482')):
            q(R,c,(x,y,z),(w,w,h),.97,skip=(4,5))
        # Slender knee braces meet a timber return behind the roof lip.
        b.beam(T,'ae7746',(x,y,2.434),(x-.38*s,y,2.841),.105,.092,.98)
        b.beam(T,'9e6238',(x,y,2.455),(x,y+.396,2.849),.097,.095,.96)
        b.tube(R,'bfa272',(x,y-.142,2.624),(x,y-.168,2.624),.025,7)
    ledge(T,'624329',2.318,-6.098,-4.696,.15,2.849,2.936,.94)
    for i in range(11):
        y=-6.031+i*.124
        q(T,('a16d40','b37c4a','986335','af7950')[i%4],(0,y,2.839),
          (4.44 if i==0 else 4.565,.118,.032),.90,skip=(4,))
    ledge(R,'1d4d4c',2.397,-6.155,-4.69,.173,2.881,3.08,.95)
    ledge(R,'4b8175',2.430,-6.181,-4.698,.183,2.902,2.941,1.)
    ledge(R,'185954',2.454,-6.205,-4.705,.19,2.995,3.218,1.)
    ledge(R,'98b6a6',2.465,-6.216,-4.702,.19,3.181,3.208,.99)
    ledge(R,'245351',2.480,-6.230,-5.342,.19,3.211,3.341,.979)
    ledge(R,'658e85',2.488,-6.232,-5.338,.19,3.309,3.369,.99)
    for s in (-1,1):
        q(T,'895839',(1.606*s,-6.197,3.088),(1.192,.044,.158),.94,skip=(1,))
        _plate(b,1.606*s,-6.221,3.088,1.152,.141,(4,390,670,502))
    b.panel(R,'133d41',0,-6.261,3.061,1.967,.101,.292,.023)
    _plate(b,0,-6.266,3.062,1.879,.212,(2,199,670,277))
    # Vented structural infill beneath the main enamel nameplate.
    for i in range(12):
        q(R,'3a6660',((i-5.5)*.371,-5.964,3.462),(.051,.107,.218),.99,skip=(4,5))
    for s in (-1,1):
        q(R,'375053',(s*1.635,-5.861,3.813),(.081,.123,.964),.94)
        b.beam(R,'506b69',(s*1.635,-5.875,4.152),(s*1.635,-5.403,3.348),.057,.071,.91)
    b.panel(R,'1b4244',0,-6.098,3.925,4.68,.184,.891,.045,.96)
    b.panel(R,'81ab9b',0,-6.117,3.925,4.602,.025,.848,.011,.98)
    _plate(b,0,-6.122,3.924,4.564,.818,(2,2,1021,186))
    # Low-profile diffusers under the covered bay and at each jamb.
    for s in (-1,1):
        x=s*.751
        q(R,'384d4a',(x,-5.46,2.812),(.548,.153,.041),.89,skip=(4,))
        q(M,'fff7df',(x,-5.46,2.790),(.503,.121,.026),1.18,skip=(4,))
        x=s*1.641
        q(R,'37585a',(x,-4.749,2.223),(.115,.118,.269),.94,skip=(1,))
        q(R,'3c5b5a',(x,-4.834,2.352),(.222,.212,.056),.97)
        q(M,'f9f0d6',(x,-4.853,2.221),(.168,.142,.215),(.89,1.18),skip=(4,5))
        q(R,'315151',(x,-4.849,2.101),(.193,.179,.041))
        q(R,'315151',(x,-4.924,2.220),(.174,.011,.013),skip=(1,))
    # Notice cabinet between two window bays, clear of the accessible ramp.
    u=-4.765
    b.panel(T,'795337',u,-4.817,1.804,.868,.132,.881,.024)
    _plate(b,u,-4.821,1.805,.782,.747,(691,196,1019,506))
    q(R,'52766f',(u,-4.783,2.269),(.960,.198,.056))
    q(R,'88a49a',(u,-4.871,2.259),(.951,.036,.027))
    for v in (-1,1):
        q(T,'ac754b',(u+v*.417,-4.823,1.804),(.037,.038,.805),.97,skip=(1,))
    q(T,'ad7440',(u,-4.807,1.386),(.863,.087,.054),.97)


def _fittings(b):
    """A projecting wayfinding blade, two service condensers above head
    level, and a louvred return vent. No additional obstacle at ground level."""
    f=b.face; q=b.box
    # The enamel can be identified from either direction along the valley.
    x=4.77; y=-5.101; h=2.57
    q(R,'305657',(x,-4.732,2.66),(.158,.091,.423),.95,skip=(1,))
    for z in (2.430,2.778):
        q(R,'4d766f',(x,-4.857,z),(.057,.235,.047),.97,skip=(1,))
    q(R,'193e42',(x,y,h),(.088,.521,.525))
    for s in (-1,1):
        b.at(x,y,0,s*pi/2)
        q(R,'9cbaaa',(0,-.047,h),(.491,.016,.498),.99,skip=(1,))
        _plate(b,0,-.057,h,.47,.471,(17,10,185,178))
    for u in (-4.10,4.10):
        b.at(u,4.7,0,pi); z=2.622
        # Corrosion-resistant housing, folded top lip and service fittings.
        q(R,'557471',(0,-.041,z),(.768,.089,.46),.82,skip=(1,))
        b.panel(R,'d3d0be',0,-.264,z,.815,.211,.465,.017,.97)
        q(R,'e8e1cf',(0,-.155,z+.237),(.834,.238,.025),.98)
        q(R,'79877c',(.251,-.267,z),(.015,.009,.418),.86,skip=(1,))
        for j in range(8):
            q(R,'697a74',(.322,-.268,z-.161+j*.031),(.104,.014,.012),.89,skip=(1,))
        q(R,'3b6f6a',(.318,-.267,z+.135),(.101,.017,.051),.93,skip=(1,))
        for s in (-1,1):
            q(R,'536364',(s*.297,-.136,2.366),(.047,.264,.045),.91,skip=(1,))
        # Fan, rim and wire guard. Narrow strips rather than solid cylinders.
        xc=-.081; count=18
        def point(a,r,d):return (xc+r*cos(a),d,z+r*sin(a))
        b.tube(R,'2f3f40',(xc,-.268,z),(xc,-.256,z),.196,18,.89)
        for j in range(6):
            a=2*pi*j/6
            blade=[point(a,.036,-.269),point(a+.13,.149,-.269),
                     point(a+.55,.176,-.269),point(a+.93,.135,-.269),point(a+.43,.033,-.269)]
            f(R,'50605c',blade[:4],.91)
            f(R,'50605c',[blade[0],blade[3],blade[4]],.91)
        for j in range(count):
            a=j*2*pi/count; d=(j+1)*2*pi/count
            for r,w,c in ((.068,.005,'a9b6ab'),(.106,.005,'97a395'),(.147,.006,'aab4a7'),(.189,.012,'e0ddc7')):
                f(R,c,[point(a,r-w,-.274),point(a,r,-.274),point(d,r,-.274),point(d,r-w,-.274)],.99)
            if j%3==0:
                f(R,'b3b9ad',[point(a-.05,.034,-.277),point(a-.018,.187,-.277),
                               point(a+.018,.187,-.277),point(a+.05,.034,-.277)],.95)
        b.tube(R,'c9c9b2',(xc,-.279,z),(xc,-.271,z),.038,10,.96)
        # Short channel and two saddles into the eaves.
        q(R,'c5c1aa',(.542,-.026,2.852),(.074,.061,.518),.92,skip=(1,))
        q(R,'c5c1aa',(.474,-.03,2.608),(.139,.059,.053),.93,skip=(1,))
        for z1 in (2.702,2.991):q(R,'888f7f',(.542,-.035,z1),(.097,.069,.034),.89,skip=(1,))
    b.at(8,0,0,pi/2)
    b.panel(R,'c7c3aa',0,-.077,2.627,.727,.089,.411,.017,.95)
    q(R,'394d4e',(0,-.077,2.628),(.622,.017,.328),.83,skip=(1,))
    for i in range(6):
        q(R,'8c9a8e',(0,-.111,2.493+i*.053),(.615,.067,.025),.93,skip=(1,))
    b.at()


def build():
    b=Builder()
    b.box(M,'857d6f',(0,0,.0335),(15.992,9.392,.243),.84)
    b.box(M,'fff6dc',(0,0,3.288),(15.54,8.90,.076),.974)
    for row in range(4):_wall(b,row)
    b.at();_roof(b)
    _door(b);_approach(b);_canopy(b);_fittings(b)
    obs=b.finish()
    for ob in obs:
        if ob.name.startswith('EXT_Door_') and not ob.name.endswith('_Joinery'):
            name=ob.name.replace('_Glazing','_Joinery').replace('_Folded_metal','_Joinery').replace('_Enamel','_Joinery')
            parent=next(a for a in obs if a.name==name)
            loc=ob.location.copy(); ob.parent=parent; ob.location=loc-parent.location
    return obs
