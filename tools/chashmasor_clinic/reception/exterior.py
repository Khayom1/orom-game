"""OROM / LR087 – one-story, fictional public reception. Z up, metres, entry -Y.
Independent game preview, no address, real insignia or non-public areas.
Run build() under Blender with Pillow, numpy and DejaVu Sans Bold installed.
The shared OROM mesh/texture helpers below are embedded for offline rebuilds;
the architecture, relief, finishes, signs and fittings are specific to this asset.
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

WALL='f0e4c8'; LIME='fff1d8'; IVORY='fff7e7'; SAND='c8b392'; FLINT='998f7e'; MORTAR='726855'
INK='183048'; BLUE='284d6a'; DENIM='406a84'; LAPIS='346382'; IRON='34414a'; SLATE='596774'
DARK='3e2b22'; WALNUT='784932'; WOOD='996340'; HONEY='bc875b'; GOLD='d9ab64'; TIN='949692'
def _hashnoise(rng,n,kx,ky):
    """Continuous periodic value noise: integer cycle on both tile axes."""
    A=rng.normal(size=(ky,kx)).astype('f')
    xx=np.arange(n,dtype='f')*kx/n; yy=np.arange(n,dtype='f')*ky/n
    ix=xx.astype(np.int32); iy=yy.astype(np.int32)
    x=xx-ix; y=yy-iy; x=x*x*(3-2*x); y=y*y*(3-2*y)
    B=A[:,ix]*(1-x)+A[:,(ix+1)%kx]*x
    return B[iy,:]*(1-y[:,None])+B[(iy+1)%ky,:]*y[:,None]

def _render_coat():
    """Each facade receives a unique weather pattern in real-space coordinates.
    Lime trowelling, fine scratches, eave shading and localized sill runoff
    remain in the GLB under flat mobile lighting. No baked cast shadows.
    """
    n=472; rng=np.random.default_rng(90877)
    def make(w,ww,centers,radius,south=False,gable=False):
        def N(k,j):
            noise=rng.normal(size=(j,k)).astype('f')
            return np.asarray(Image.fromarray(noise).resize((ww,n),Image.Resampling.BICUBIC))
        x=np.linspace(-w/2,w/2,ww,dtype='f')[None,:]
        z=np.linspace(4.1,-.05,n,dtype='f')[:,None]
        def clip(v):return np.clip(v,0,1)
        def bell(q):return np.exp(-np.minimum(q*q,60))
        def drip(zt,d):return np.exp(-np.maximum((zt-z)/d,0))*clip((zt-z)*60)
        weave=N(14,7); trowel=N(int(w*20),67); rain=N(int(w*10),6); fine=N(int(w*37),16)
        grain=rng.normal(size=(n,ww)).astype('f')
        rough=N(int(w*4),17)+.37*trowel+.27*grain
        lime=clip(.8+weave*1.3+.71*rough)
        pits=clip((grain-1.45)*1.86)
        raw=234+weave*5.6+trowel*4+rough*2.6+rain*1.6+grain*(3.9 if south else 2.4)+lime*4-15*pits
        stain=drip(3.025,.21)*clip(.45+.25*rain+.16*fine+.17*rough)
        stain+=.45*drip(3.05,.21)
        if gable:stain+=drip(3.87-abs(x)*.1836,.215)*(.67+.17*rain)
        stain+=.43*bell((abs(x)-(w*.5-.22))/.18)
        splash=clip((.946-z)*2.75+.08*rough+.09*rain+.06*grain)
        moss=clip((.76-z)*4.1+.19*rough+.16*fine)
        scratches=clip((rough+.26*grain-1.36)*1.8)
        salt=clip((rough+.14*trowel+.47*rain+.22*grain-1.65)*2.1)*clip((1.38-z)*2.1)
        for c in centers:
            d=abs(x-c)
            span=clip((radius+.193-d)*21)
            stain+=drip(2.80,.134)*span*clip(.65+.18*rain+.17*fine)
            stain+=drip(1.006,.171)*span*clip(.65+.2*rain+.18*fine)
            stain+=.47*bell((d-radius-.079)/.141)*clip((z-.935)*13)*clip((2.80-z)*12)
            stain+=.37*drip(1.005,.112)*span
            for side in (-1,1):
                u=c+side*(radius+rng.uniform(.065,.159))
                stain+=drip(1.005,rng.uniform(.21,.56))*bell((x-u+.013*rain+.005*trowel)/rng.uniform(.036,.087))*clip(.67+.17*fine)
                stain+=drip(1.005,rng.uniform(.24,.52))*bell((x-u-side*.042+.006*trowel)/.012)*.45
                stain+=drip(2.807,rng.uniform(.26,.70))*bell((x-c-side*(radius+.141)+.008*rain)/.047)*clip(.63+.19*fine)
        for side in (-1,1):
            if gable:
                u=4.062*side
                stain+=bell((x-u+.012*weave)/.125)*(.44+.075*rain+.084*rough)
                for hh in (.69,1.79,2.80):stain+=bell((x-u+.035*fine)/.12)*drip(hh,.26)*.43
            if south:
                stain+=clip((2.67-z)*30)*bell((x-side*.952+.021*rain)/.113)*.42
                stain+=bell((x-side*.951+.044*rain)/.182)*bell((z-1.05)/.42)*(.5+.13*rough)
        if south:
            stain+=.78*bell(x/1.72)*bell((z-2.77)/.69)
            stain+=.77*bell((abs(x)-1.01)/.225)*bell((z-.435)/.54)
            stain+=.47*bell((x-2.928)/.90)*bell((z-.686)/.29)
            stain+=.65*bell(x/1.44)*bell((z-3.374)/.265)
        if south:
            # Two existing lamp feet leave a tight contact and rain-washed trail.
            s=abs(x)-1.286
            stain+=.81*bell(s/.093)*bell((z-2.183)/.167)
            stain+=.39*drip(2.07,.30)*bell((s+.008*fine)/.05)
        cracks=Image.new('L',(ww,n)); d=ImageDraw.Draw(cracks)
        pts=[(c+(radius+.065)*(1 if i%2 else -1),.995) for i,c in enumerate(centers)]
        if south:pts.extend([(1.114,2.646),(-1.18,1.47),(3.68,2.894),(-3.55,2.802)])
        for px,pz in pts:
            v=[]; drift=rng.uniform(-.021,.021)
            for j in range(int(rng.integers(6,21))):
                v.append(((px/w+.5)*(ww-1),(4.1-pz)*n/4.15))
                px+=drift+rng.uniform(-.029,.024); pz-=rng.uniform(.013,.045)
            d.line(v,fill=int(rng.integers(28,77)),width=1)
        raw-=np.asarray(cracks,dtype='f')
        raw-=46*stain+27*splash+16*moss
        raw+=21*salt
        scuff=clip((stain+.31*rough+.2*grain-.68)*3)*scratches
        raw-=30*scuff
        return np.stack((raw+3*stain+4*splash,raw-4*stain-5*splash,raw-10*stain-14*splash-8*moss),axis=2)
    return np.vstack((make(8.8,1344,(-2.52,2.52),.85,True,True),
                       make(8.8,1344,(),.85,False,True),
                       np.hstack((make(6.4,672,(-1.43,1.43),.75),make(6.4,672,(),.75)))))

def _ceramic():
    """Enamel plate + lintel inlay + community corkboard, one small atlas.
    DejaVu is used to print Tajik words to pixels; no font file is bundled.
    """
    n=3
    im=Image.new('RGB',(1024*n,512*n),'#173351')
    d=ImageDraw.Draw(im); rng=random.Random(38783)
    def p(*a):return tuple(int(round(v*n)) for v in a)
    def stroke(a,b,c,w=1):d.line([p(*a),p(*b)],fill=c,width=max(1,round(w*n)))
    def printline(txt,box,ink,track=6):
        fontpath=Path('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf')
        font=ImageFont.truetype(str(fontpath) if fontpath.exists() else 'DejaVuSans-Bold.ttf',n*124)
        inkmap=Image.new('L',(n*1480,n*192),0)
        br=ImageDraw.Draw(inkmap); x=n*14
        for ch in txt:
            br.text((x,n*10),ch,font=font,fill=255); x+=font.getlength(ch)+track*n
        x0,y0,x1,y1=p(*box)
        mask=inkmap.crop(inkmap.getbbox()).resize((x1-x0,y1-y0),Image.Resampling.LANCZOS)
        for delta,c in ((2,'#060f24'),(-1,'#fffbee'),(0,ink)):
            im.paste(c,(x0,y0+delta*n,x1,y1+delta*n),mask)
    for y0,y1,w,txt,box in ((2,178,1021,'МИЛИТСИЯ',(121,43,902,137)),(183,297,697,'ҚАБУЛГОҲ',(52,207,645,279))):
        cx=w/2; cy=(y0+y1)/2
        for y in range(y0,y1+1):
            t=(y-y0)/(y1-y0); a=round(8*cos((t-.31)*2.95))
            stroke((1,y),(w,y),(18+a,51+a,84+a),1.3)
        for inset,th,col in ((3,4,'#a47942'),(7,1.3,'#f6d99a'),(11,1.5,'#d6af6e')):
            d.rounded_rectangle(p(2+inset,y0+inset,w-inset,y1-inset),7*n,outline=col,width=round(th*n))
        for u in (23,w-21):
            for v in (y0+20,y1-20):
                for r,c in ((5,'#130e0a'),(4,'#a57441'),(3,'#ead09f')):
                    d.ellipse(p(u-r,v-r,u+r,v+r),c)
                stroke((u-2,v-1),(u+2,v+1),'#594326',1.)
        if w>800:
            for u in (66,w-63):
                for i in range(8):
                    a=i*pi/4
                    def star(r,b=0):return p(u+r*cos(a+b),cy+r*sin(a+b))
                    d.polygon([star(7),star(24,.298),star(38),star(24,-.298)],'#f1cf89')
                    d.polygon([star(12),star(23,.143),star(31),star(23,-.143)],'#24405c')
                d.ellipse(p(u-5,cy-5,u+5,cy+5),fill='#fff1d0')
        printline(txt,box,'#fff4d8',10)
    # Geometric woven medallion strip, a local woodwork note rather than a badge.
    for j in range(2):
        w=694; yt=308+j*63; mid=yt+28
        d.rectangle(p(2,yt,w,yt+56),fill=('#21455e','#75462f')[j])
        for yy in (yt+2,yt+53):stroke((3,yy),(w,yy),'#daaa63',2)
        for i in range(12):
            x=33+i*57
            for r,c in ((28,'#d8ad72'),(23,'#3e6571'),(16,'#a46742'),(10,'#e7ce94'),(5,'#244257')):
                d.polygon([p(x-r,mid),p(x,mid-r*.80),p(x+r,mid),p(x,mid+r*.80)],fill=c)
    # Small, generic civic board. Decorative strokes, no real personal data.
    d.rectangle(p(714,188,1020,504),fill='#8a6344')
    d.rectangle(p(718,192,1016,246),fill='#203e55')
    printline('ЭЪЛОНҲО',(752,205,982,232),'#fff1da')
    for x,y,w,h,c in ((725,254,77,116,'#ffe6bc'),(805,251,108,153,'#efe5c9'),(921,265,89,112,'#ece3c4'),(722,377,75,115,'#d9e3dd'),(821,397,81,92,'#f9f3e4'),(909,383,99,110,'#ece7d8')):
        d.rectangle(p(x+2,y+3,x+w+2,y+h+3),fill='#644828')
        d.rectangle(p(x,y,x+w,y+h),fill=c)
        d.rectangle(p(x+8,y+11,x+w-20,y+16),fill=rng.choice(['#774a30','#1d4a68']))
        for i in range(y+24,y+h-9,5):
            if rng.random()>.08:stroke((x+8,i),(x+w-rng.randint(5,18),i),'#97856b',.8)
        d.ellipse(p(x+w/2-2.5,y+1,x+w/2+2.5,y+6),fill='#562d29')
    a=np.asarray(im.resize((1024,512),Image.Resampling.LANCZOS),dtype='f').copy()
    # Avoid paying JPEG entropy for invisible white noise on blue enamel.
    a+=np.random.default_rng(888).normal(0,.48,(512,1024,1))
    return a

def _textures():
    # One tiled luminance field per family + paint tint and contact AO in COLOR_0.
    rng=np.random.default_rng(8724)
    def tex(a,name,mode='sRGB',quality=81):
        path=Path(tmp)/(name+'.jpg')
        img=Image.fromarray(np.clip(a,0,255).astype('uint8')).convert('RGB')
        img.save(path,quality=quality,subsampling=2 if name=='Facade_runoff' else 0,optimize=True)
        t=bpy.data.images.load(str(path),check_existing=False)
        t.name='OROM_office_'+name; t.colorspace_settings.name=mode
        t.pack()
        return t
    def normal(h,strength):
        dx=np.roll(h,1,axis=1)-np.roll(h,-1,axis=1)
        dy=np.roll(h,-1,axis=0)-np.roll(h,1,axis=0)
        d=np.stack((strength*dx,strength*dy,np.ones_like(h)),axis=2)
        d/=np.sqrt(np.sum(d*d,axis=2,keepdims=True))
        return 127.5+127.5*d
    output={}
    with tempfile.TemporaryDirectory(prefix='orom_office_') as tmp:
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
        coat=Image.fromarray(np.clip(_render_coat(),0,255).astype("uint8")).resize((1344,1152),Image.Resampling.LANCZOS)
        output[E]=(tex(np.asarray(coat),'Facade_runoff',quality=79),output[M][1])
        sign=_ceramic()
        output[S]=(tex(sign,'Public_Enamel',quality=91),None)
    return output
def _materials():
    tx=_textures(); ret={}
    for k,rough,metal in ((M,.87,0),(E,.84,0),(T,.535,.015),(R,.48,.39),(S,.325,.24),(G,.175,.03)):
        mat=bpy.data.materials.new('OROM.OFFICE.EXT.'+k); mat.use_nodes=True
        nodes=mat.node_tree.nodes; links=mat.node_tree.links
        p=nodes.get('Principled BSDF'); p.inputs['Roughness'].default_value=rough; p.inputs['Metallic'].default_value=metal
        if k==G:
            p.inputs['Base Color'].default_value=(.106,.225,.306,1.)
            p.inputs['Alpha'].default_value=.29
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
        if k==M and self.coat is not None and max(v[1] for v in verts)<.001 and min(v[2] for v in verts)>=.36 and max(v[2] for v in verts)<=4.05:
            # Unbroken facade-space atlas. Trim sides are left on the tiled
            # mineral material to avoid a singular tangent basis.
            normal=(Vector(verts[1])-Vector(verts[0])).cross(Vector(verts[2])-Vector(verts[0]))
            if abs(normal.y)>1e-7:
                k=E; row=self.coat
                uv=[(v[0]/8.8+.5 if row<2 else v[0]/12.8+.25+.5*(row-2),
                     1-(min(row,2)+(4.10-v[2])/4.15)/3) for v in verts]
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
        if caps:self.face(k,c,lo[::-1],shade);self.face(k,c,hi,shade)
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

def _window(b,x,r):
    """Recessed timber casements, an opening transom, sill drip and hardware."""
    q=b.box; f=b.face
    for s in (-1,1):
        u=x+s*r
        v=[(u,0,1.06),(u,.27,1.06),(u,.27,2.67),(u,0,2.67)]
        f(M,LIME,v if s<0 else v[::-1],[.84,.71,.63,.70])
    f(M,SAND,[(x-r,0,2.67),(x-r,.27,2.67),(x+r,.27,2.67),(x+r,0,2.67)],.74)
    f(M,'c3b597',[(x-r,0,1.06),(x+r,0,1.06),(x+r,.27,1.06),(x-r,.27,1.06)],.81)
    # Cast sills are wider outside, with a recess beneath the nose.
    h=2*r
    q(M,'ae9f86',(x,-.076,.969),(h+.157,.148,.044),.80)
    b.panel(M,'d6c3a6',x,-.183,1.018,h+.356,.211,.092,.012,.97)
    q(M,'b7a990',(x,.14,1.068),(h+.034,.285,.043))
    q(T,'e6d0af',(x,.262,1.078),(h+.132,.121,.059))
    # Stone-framed reveals, fine blue shadow lines and warm oak bead.
    for s in (-1,1):
        q(M,'c5b599',(x+s*(r+.072),-.014,1.879),(.141,.037,1.638),.89)
        b.panel(M,LIME,x+s*(r+.05),-.064,1.88,.093,.072,1.64,.009,.95)
        q(T,BLUE,(x+s*(r-.017),.026,1.867),(.041,.072,1.594),.91)
        q(T,DENIM,(x+s*(r-.066),.111,1.869),(.097,.131,1.581))
        q(T,INK,(x+s*(r-.112),.109,1.864),(.024,.081,1.508))
        q(T,WOOD,(x+s*(r-.131),.119,1.865),(.021,.071,1.495))
    b.panel(M,'e6d4b8',x,-.074,2.721,h+.312,.086,.106,.011,.92)
    q(M,'f1e7cd',(x,-.054,2.805),(h+.397,.15,.059),.97)
    q(M,'ad9b7c',(x,-.052,2.652),(h+.113,.113,.033),.84)
    for z,t in ((1.124,.093),(2.236,.088),(2.605,.082)):
        q(T,DENIM,(x,.108,z),(h-.19,.135,t),.94)
        q(T,BLUE,(x,.034,z),(h-.139,.035,t*.46),.98)
    for z in (1.181,2.184,2.288,2.555):
        q(T,WOOD,(x,.121,z),(h-.23,.053,.019),.96)
    q(T,BLUE,(x,.106,1.685),(.085,.137,1.057))
    b.panel(T,DENIM,x,.002,1.689,.052,.066,1.072,.005)
    q(T,BLUE,(x,.117,2.425),(.05,.088,.313))
    for s in (-1,1):
        # Soft gasket and an inner latch, casement hinges.
        q(T,'1f394b',(x+s*.049,.114,1.68),(.017,.077,1.037))
        q(T,'b88a5b',(x+s*.064,.13,1.677),(.014,.051,1.019))
        for z in (1.315,2.029):
            q(R,SLATE,(x+s*(r-.109),.046,z),(.043,.024,.079),.86)
            b.tube(R,'977346',(x+s*(r-.105),.034,z-.046),(x+s*(r-.105),.034,z+.046),.011,6)
        q(R,'b18b54',(x+s*.045,.19,1.573),(.023,.023,.125))
    f(G,'ffffff',[(x-r+.11,.136,1.147),(x+r-.11,.136,1.147),(x+r-.11,.136,2.59),(x-r+.11,.136,2.59)])

def _foundation_course(b,l,r):
    """Three overlapping courses of broken local fieldstone. All edges have
    small, irregular nosings rather than painted-on lines or perfect brick."""
    f=b.face; q=b.box; rng=b.rng; width=r-l
    f(M,'675d51',[(l,0,-.08),(r,0,-.08),(r,0,.563),(l,0,.563)],[.59,.59,.88,.88])
    for j,(z0,z1) in enumerate(((-.08,.147),(.147,.342),(.342,.536))):
        at=l
        while at<r-.02:
            span=rng.uniform(.275,.739)
            if r-at-span<.201:span=r-at
            end=min(r,at+span)
            tone=rng.choice(('b2a494','c5b595','908677','b9ad9d','c2b399','968e83','aa9c83','a79d90','777267','b8a990'))
            out=-rng.uniform(.024,.056); bias=rng.uniform(-.015,.015)
            c=[(at+.004,z0+.004),(end-.004,z0+.004),(end-.004,z1-.004),(at+.004,z1-.004)]
            back=[(xx,-.001,zz) for xx,zz in c]
            front=[(xx+rng.uniform(.009,.035)*(1 if k in (0,3) else -1),out+(bias if k in (0,3) else 0),zz+rng.uniform(.009,.023)*(1 if k<2 else -1)) for k,(xx,zz) in enumerate(c)]
            tint=rng.uniform(.85,1.04)*(.78,.91,1.)[j]
            f(M,tone,front,[.77*tint,.81*tint,tint*.97,tint])
            for k in range(4):f(M,tone,[front[k],back[k],back[(k+1)%4],front[(k+1)%4]],tint*(.63,.83,1.03,.86)[k])
            at=end
    q(M,'947f65',((l+r)/2,-.029,.552),(width+.05,.07,.049),.89)
    q(M,'c2af94',((l+r)/2,-.037,.589),(width+.076,.088,.057),.95)
    q(M,'ead9b9',((l+r)/2,-.035,.624),(width+.091,.098,.022),.90)

def _wall(b,width,centers,r,row):
    """Four continuous wall skins, thickness .27m with real punched apertures."""
    q=b.box; f=b.face; half=width/2; south=row==0; gable=row<2
    ranges=[(-half,-.928),(.928,half)] if south else [(-half,half)]
    for l,h in ranges:_foundation_course(b,l,h)
    for inside in (False,True):
        y=.27 if inside else 0.
        b.coat=None if inside else row
        color=LIME if inside else WALL
        def rect(left,right,z0,z1,lo=.99,hi=1.0):
            if right-left<1e-5:return
            v=[(left,y,z0),(right,y,z0),(right,y,z1),(left,y,z1)]; shade=[lo,lo,hi,hi]
            if inside and row==1 and z0==1.06:
                # Low-frequency rear wall contact. Only this broad uninterrupted
                # panel needs extra vertices. The figures below are in hall
                # coordinates and follow the actual frame and clock footprints.
                def tone(a,b):
                    t=lo+(hi-lo)*(b-z0)/(z1-z0)
                    near=min(max(abs(a-.32)-1.561,abs(b-2.132)-.4895),
                             max(abs(a-2.905)-.6695,abs(b-2.)-.533),
                             hypot(a+1.818,b-2.28)-.24)
                    u=1/(1+max(near,0)*15)
                    return t*(1-.39*u*u)
                xs=[left,-2.21,-2.0,-1.818,-1.63,-1.48,-1.241,1.881,2.06,2.235,3.574,3.77,right]
                zs=[z0,1.35,1.475,1.65,2.04,2.28,2.53,2.616,z1]
                for a,b in zip(xs,xs[1:]):
                    for c,d in zip(zs,zs[1:]):
                        pts=[(a,y,d),(b,y,d),(b,y,c),(a,y,c)]
                        f(M,color,pts,[tone(u,v) for u,_,v in pts])
            else:
                f(M,color,v[::-1] if inside else v,shade[::-1] if inside else shade)
        for l,h in ranges:
            l=max(-half+y,l); h=min(h,half-y); x=l
            rect(l,h,.208 if inside else .56,1.06,.83 if inside else .93,.985)
            for c in centers:
                if c<l or c>h:continue
                rect(x,c-r,1.06,2.67,.985,.99);x=c+r
            rect(x,h,1.06,2.67,.985,.99)
            rect(l,h,2.67,3.087 if inside else 3.177,.99,.87)
        if south:rect(-.928,.928,2.568,3.087 if inside else 3.177,.85,.87)
        if gable and not inside:
            f(M,WALL,[(-half,0,3.177),(half,0,3.177),(0,0,3.964)],[.87,.87,.84])
    b.coat=None
    # Continuous solid bounds for buried-face culling, never used as collision.
    for l,h in ranges:
        x=l
        for c in centers:
            if c<l or c>h:continue
            b.block(((x+c-r)/2,.135,1.644),(c-r-x,.27,3.0))
            b.block((c,.135,.617),(2*r,.27,.881))
            b.block((c,.135,2.91),(2*r,.27,.476)); x=c+r
        if h>x:b.block(((h+x)/2,.135,1.644),(h-x,.27,3.0))
    for c in centers:_window(b,c,r)
    # Quoins with alternating returns, dark timber tie and shadow reveals.
    for s in (-1,1):
        for j in range(6):
            w=.18 if (j+int(gable))%2==0 else .265
            q(M,'eee0c5',(s*(half-.5*w+.018),-.012,.826+j*.393),(w,.037,.386),(.94,.97))
    q(M,'cab996',(0,-.022,2.956),(width+.071,.060,.068),.89)
    q(T,'684630',(0,-.047,3.039),(width+.127,.117,.128),.88)
    q(T,HONEY,(0,-.074,3.095),(width+.158,.08,.035),.79)
    if gable:
        q(T,'d6aa76',(0,-.048,3.121),(width+.122,.122,.026),.82)
    if row==2:
        # Weatherproof community board between the two west windows.
        b.panel(T,WALNUT,0,-.092,1.675,.964,.106,1.002,.019)
        _plate(b,0,-.095,1.676,.859,.895,(715,189,1019,504))
        for side in (-1,1):q(T,WOOD,(side*.45,-.096,1.679),(.035,.057,.929))
        q(T,WOOD,(0,-.089,2.172),(1.01,.16,.065))
        q(R,SLATE,(0,-.09,2.205),(1.048,.192,.032))
        q(T,'ae7551',(0,-.073,1.196),(.988,.137,.048))

def _roof(b):
    """Two true folded sheet-metal fields, runoff on each side. The
    diagonal fascia and under-deck remain solid from human eye height."""
    q=b.box; f=b.face
    slope=.83/4.52; pitch=atan2(.83,4.52); length=hypot(.83,4.52)
    # Use local X along global Y, local Y opposite world X.
    b.at(0,0,0,pi/2)
    for s in (-1,1):
        trans=Matrix.Translation((0,s*2.26,3.605-.075))@Matrix.Rotation(-s*pitch,4,'X')
        q(T,'805538',(0,0,0),(7.017,length,.135),.78,trans)
        for i in range(16):
            x=-3.516+.4395*i; x1=x+.4395
            col=b.rng.choice(('55616e','515f6c','535f68','56636c','52616f','4c5966'))
            u=(i+(2 if s>0 else 0))/5.
            v=[(x,0,4.02),(x,s*4.52,3.19),(x1,s*4.52,3.19),(x1,0,4.02)]
            uv=[(u,.987),(u,.021),(u+.20,.021),(u+.20,.987)]
            shade=[.86,.78,.80,.86]
            if s>0:v.reverse();uv.reverse();shade.reverse()
            f(R,col,v,shade,uv=uv)
            if i>0:
                profile=((-0.017,-.001),(-.006,.026),(.006,.026),(.017,-.001))
                for j in range(3):
                    a,h0=profile[j]; c,h1=profile[j+1]
                    v=[(x+a,0,4.02+h0),(x+a,s*4.52,3.19+h0),(x+c,s*4.52,3.19+h1),(x+c,0,4.02+h1)]
                    f(R,'677580' if j==1 else '475764',v if s<0 else v[::-1],.97)
        for d in (-1,1):
            xf=Matrix.Translation((d*3.517,s*2.252,3.605-.079))@Matrix.Rotation(-s*pitch,4,'X')
            q(T,'805232',(0,0,0),(.094,length+.037,.177),.87,xf)
            q(T,'c9945e',(0,0,-.053),(.111,length+.04,.031),.94,xf)
            q(R,'3d4e5c',(0,0,.078),(.124,length+.049,.066),.96,xf)
            q(R,'78808a',(0,0,.106),(.126,length+.043,.02),.94,xf)
            # Exposed rafter tails under deep gable overhangs.
            for j in range(6):
                y=s*(.38+j*.712)
                q(T,'86583a',(d*3.29,y,3.836-abs(y)*slope),(.426,.083,.100),.8)
        q(T,DARK,(0,s*4.48,3.104),(7.062,.098,.161))
        q(R,'4f616f',(0,s*4.514,3.173),(7.072,.061,.077))
        xf=Matrix.Translation((0,s*.098,4.025))@Matrix.Rotation(-s*pitch,4,'X')
        q(R,'616e78',(0,0,0),(7.143,.221,.043),.98,xf)
        # Bent eaves gutter with a narrow, brighter rolled rim.
        q(R,'434f5a',(0,s*4.556,3.073),(7.095,.136,.041),.89)
        q(R,'5a6e79',(0,s*4.609,3.112),(7.099,.033,.104))
        q(R,'818e8e',(0,s*4.622,3.162),(7.11,.035,.029))
        for j in range(9):
            u=-3.226+j*.8065
            q(R,'445261',(u,s*4.554,3.098),(.044,.166,.12),.88)
    b.tube(R,'6e7981',(-3.58,0,4.041),(3.58,0,4.041),.038,10)
    b.at()
    # Front and rear leaders, brackets and angled discharge shoes.
    for s in (-1,1):
        for d in (-1,1):
            x=4.062*s; y=3.223*d
            p=[(s*4.556,d*3.372,3.087),(s*4.556,d*3.372,2.925),(x,y,2.71),(x,y,.238),(x,3.461*d,.102)]
            for j in range(4):b.tube(R,'697880' if j!=2 else '818883',p[j],p[j+1],.057 if j<3 else .061,8,.9,caps=(j==3))
            for z in (.686,1.79,2.738):
                b.tube(R,'3b4d57',(x,y,z-.021),(x,y,z+.021),.065,8,.93,caps=False)
                q(R,IRON,(x,3.152*d,z),(.159,.088,.042))
            b.tube(R,'53616d',p[0],(p[0][0],p[0][1],3.00),.077,8,.89)
            b.tube(R,'29373c',(x,3.463*d,.102),(x,3.467*d,.10),.048,8,.72)

def _portal(b):
    """Open public doorway. Pivot origin is the physical hinge line on
    each leaf. No opaque aperture or mock interior in this near model."""
    q=b.box;f=b.face
    q(M,'c3b49b',(0,-2.971,.224),(1.86,.288,.032),.89)
    for s in (-1,1):
        q(T,WALNUT,(s*.883,-2.972,1.405),(.086,.301,2.33),.89)
        q(T,'93613e',(s*.927,-3.118,1.403),(.167,.069,2.324))
        q(T,'b68258',(s*1.009,-3.149,1.4),(.029,.048,2.307))
        q(T,WOOD,(s*.934,-2.831,1.413),(.14,.048,2.337),.92)
        q(T,'574231',(s*.851,-3.063,1.37),(.025,.064,2.26))
        q(M,'ac9b81',(s*.978,-3.118,.389),(.208,.106,.303),.87)
    q(T,'74452e',(0,-2.976,2.542),(1.875,.304,.084),.85)
    b.panel(T,WOOD,0,-3.189,2.586,2.118,.097,.158,.018)
    q(T,'ab754e',(0,-3.127,2.681),(2.153,.19,.043))
    q(T,WOOD,(0,-2.828,2.562),(2.02,.064,.119))
    for s in (-1,1):
        b.part='Door_'+('West' if s<0 else 'East')
        orig=(s*.879,-3.157,.247);b.origins[b.part]=orig
        b.at(*orig,ang=s*radians(102))
        xc=-s*.431; hw=.431
        for u in (xc-.368,xc+.368):
            q(T,BLUE,(u,0,1.121),(.126,.07,2.242))
            for side in (-1,1):q(T,DENIM,(u,.037*side,1.12),(.087,.015,2.216))
        for z,h in ((.101,.202),(.873,.154),(2.148,.188)):
            q(T,BLUE,(xc,0,z),(.612,.072,h))
        q(T,WALNUT,(xc,0,.50),(.619,.051,.594))
        for side in (-1,1):
            q(T,WOOD,(xc,side*.029,.506),(.544,.011,.512),.92)
            q(T,BLUE,(xc,side*.036,.506),(.505,.019,.475))
            q(T,DENIM,(xc,side*.047,.506),(.467,.016,.435))
            # Routed lozenge repeated from the woodwork above the entry.
            # Two concentric chamfers catch opposite light as each door swings.
            def lozenge(width,depth):
                return [(xc+dx*width,side*depth,.506+dz*width)
                        for dx,dz in ((0,-1),(1,0),(0,1),(-1,0))]
            for a,d,c in ((lozenge(.164,.055),lozenge(.144,.065),'1b3e52'),
                          (lozenge(.144,.065),lozenge(.123,.055),'bc8c58')):
                for k in range(4):
                    j=(k+1)%4; verts=[a[k],a[j],d[j],d[k]]
                    f(T,c,verts if side<0 else verts[::-1],.93)
            for u in (-.262,.262):
                q(T,HONEY,(xc+u,side*.039,.506),(.024,.018,.519),.94)
            for z in (.251,.76):
                q(T,HONEY,(xc,side*.039,z),(.525,.022,.021),.91)
            q(R,'867052',(xc,.042*side,.075),(.774,.011,.092),.78)
        q(T,BLUE,(xc,0,1.813),(.623,.062,.048))
        q(T,DENIM,(xc,0,1.489),(.038,.046,1.10))
        for u in (xc-.304,xc+.304):
            q(T,WOOD,(u,.003,1.498),(.03,.059,1.114))
        for h in (.96,2.044):q(T,WOOD,(xc,0,h),(.604,.047,.024))
        f(G,'ffffff',[(xc-.306,.002,.946),(xc+.306,.002,.946),(xc+.306,.002,2.055),(xc-.306,.002,2.055)])
        u=-s*.791
        for v in (-1,1):
            q(R,'a6824c',(u,v*.048,.974),(.053,.016,.236),.93,skip=(1 if v<0 else 0,))
            # Handle collar and deep reveal beneath the brass backplate.
            b.tube(R,'d5af69',(u,v*.055,1.01),(u,v*.067,1.01),.028,7)
            b.tube(R,'c3995b',(u,v*.051,1.01),(u,v*.109,1.01),.018,7)
            b.tube(R,GOLD,(u,v*.107,1.01),(u+s*.128,v*.107,1.01),.016,7)
        for z in (.285,1.916):b.tube(R,'856e4d',(0,.006,z),(0,.006,z+.144),.021,7)
    b.at();b.part='Shell'

def _approach(b):
    q=b.box;f=b.face
    # Warm stone landing, interlocked joints and a continuous sloped walk.
    q(M,'8e816d',(0,-3.893,.045),(3.784,1.573,.268),(.72,.90))
    for j in range(3):
        for i in range(6):
            x=(i-2.5)*3.8/6; y=-3.10-(j+.5)*1.58/3
            c=b.rng.choice(('bfb6a2','c8b9a0','c5baa5','b0a38f','b8af9e'))
            shade=.8+j*.06+(.067 if abs(x)<.8 else 0)
            if j==2 and abs(x)>1.39:shade-=.12
            q(M,c,(x,y,.2045),(3.8/6-.004,1.58/3-.004,.071),shade,skip=(5,))
    for s in (-1,1):
        q(M,'a6987f',(s*1.431,-4.673,.15),(.924,.042,.045),.83)
    def H(y):return (y+7.92)*.24/3.24
    def prism(x0,x1,z0,z1,c,sh):
        a=-7.92; e=-4.68
        lo=[(x0,a,z0),(x1,a,z0),(x1,e,z0),(x0,e,z0)]
        hi=[(x0,a,z1),(x1,a,z1),(x1,e,z1+.24),(x0,e,z1+.24)]
        f(M,'d2c6af' if z1>0 else c,hi,sh); f(M,c,lo[::-1],sh*.7)
        for j in range(4):f(M,c,[hi[j],lo[j],lo[(j+1)%4],hi[(j+1)%4]],sh*.86)
    prism(-.867,.867,-.08,-.013,'91846e',.9)
    for j in range(7):
        for i in range(3):
            x0=-.861+i*.574+.0018; x1=x0+.5704
            y0=-7.92+j*3.24/7+.0017; y1=y0+3.24/7-.0034
            c=b.rng.choice(('beb399','c5b99f','c2b5a0','c9bda5'))
            z0=H(y0);z1=H(y1)
            v=[(x0,y0,z0),(x1,y0,z0),(x1,y1,z1),(x0,y1,z1)]
            f(M,c,v,[.97,.98,.96,.965] if i==1 else [.86,.93,.91,.87])
            for k in range(4):
                a=v[k];d=v[(k+1)%4]
                f(M,c,[a,(a[0],a[1],a[2]-.016),(d[0],d[1],d[2]-.016),d],.81)
    for side in (-1,1):
        x=side*.924
        prism(x-.062,x+.062,-.078,.077,'b4a58d',.96)
        for y in (-7.639,-6.228,-4.867):
            z=H(y)
            q(R,IRON,(x,y,z+.09),(.106,.127,.028),.87)
            b.tube(R,'45545d',(x,y,z+.09),(x,y,z+.926),.023,8,.95,caps=False)
            b.tube(R,'798283',(x,y,z+.098),(x,y,z+.159),.032,8,.96,caps=False)
        # Fine, painted twin rails with safe returned ends, outside clear path.
        for z,r,c in ((.542,.017,'485865'),(.924,.029,'68808d')):
            a=-7.81; end=-4.742
            b.tube(R,c,(x,a,H(a)+z),(x,end,H(end)+z),r,9,.96)
            if z>.8:
                for y,toward in ((a,.155),(end,-.104)):
                    b.tube(R,c,(x,y,H(y)+z),(x,y+toward,H(y)+z-.148),r*.94,8,.93,caps=False)

def _porch(b):
    """A modest, low single-slope portico with turned local hardwood posts.
    The tapered sections of the shafts are actual profiled geometry."""
    q=b.box; f=b.face
    for s in (-1,1):
        x=s*1.53; y=-4.45
        q(M,'897c6c',(x,y,.342),(.334,.323,.204),(.74,.97))
        q(M,'cab595',(x,y,.466),(.36,.353,.053))
        q(T,DARK,(x,y,.536),(.249,.239,.094))
        q(T,WALNUT,(x,y,.638),(.213,.212,.153))
        profile=[(.707,.114,DARK),(.736,.133,HONEY),(.769,.131,WALNUT),(.806,.103,WOOD),(.869,.104,WALNUT),
                 (.905,.092,WOOD),(2.048,.085,WALNUT),(2.083,.091,HONEY),(2.104,.103,WALNUT),
                 (2.148,.102,HONEY),(2.171,.094,WALNUT),(2.21,.086,WOOD),(2.279,.116,WALNUT),
                 (2.333,.138,HONEY),(2.359,.135,WOOD)]
        count=10
        for (a,r0,c),(d,r1,_) in zip(profile,profile[1:]):
            for i in range(count):
                def point(j,r,z):
                    angle=(j+.5)*2*pi/count
                    return (x+r*cos(angle),y+r*sin(angle),z)
                uv=[(i/count,a/2.11),((i+1)/count,a/2.11),((i+1)/count,d/2.11),(i/count,d/2.11)]
                ch=[.76,.76,.90,.90] if d-a>.9 else (.92 if r0>r1 else .84)
                f(T,c,[point(i,r0,a),point(i+1,r0,a),point(i+1,r1,d),point(i,r1,d)],ch,uv=uv)
        # Inlay follows the actual turned profile instead of a flat decal.
        for z,r in ((.957,.0928),(1.986,.0863)):
            for i in range(count):
                f(T,'c79559',[point(i,r,z),point(i+1,r,z),point(i+1,r,z+.018),point(i,r,z+.018)],.96)
        for z,w,h,c in ((2.382,.298,.047,WALNUT),(2.426,.347,.049,WOOD),(2.492,.409,.09,WALNUT)):
            q(T,c,(x,y,z),(w,w*.82,h))
        b.beam(T,WALNUT,(x,y+.021,2.154),(x,y+.519,2.648),.126,.114,.92)
        b.beam(T,WOOD,(x,y,2.143),(x-s*.452,y,2.554),.114,.103,.93)
        q(T,WALNUT,(x,-3.86,2.661),(.167,1.491,.248),.94)
        for dx,z in ((0,2.277),(-.346,2.475)):
            b.tube(R,'ae8056',(x+s*dx,y-.055,z),(x+s*dx,y-.111,z),.018,6)
    q(T,DARK,(0,-4.461,2.553),(3.541,.301,.092),.85)
    q(T,WALNUT,(0,-4.470,2.657),(3.643,.348,.159))
    q(T,HONEY,(0,-4.491,2.737),(3.748,.357,.039))
    q(T,'583828',(0,-4.602,2.560),(3.645,.109,.033))
    # Lower apron carries the secondary plate at its front, clear of the drip edge.
    q(T,'73462f',(0,-4.727,2.614),(3.688,.219,.139),.91)
    for s in (-1,1):
        _plate(b,s*1.273,-4.839,2.608,1.094,.103,(3,371,508,427))
        q(T,'c99660',(s*1.278,-4.815,2.548),(1.097,.067,.024),.87)
    b.panel(T,'543623',0,-4.884,2.595,1.53,.121,.277,.016)
    _plate(b,0,-4.888,2.595,1.434,.235,(2,183,697,297))
    # The porch deck, fascia, individual standing seams and flashing.
    angle=atan2(.23,1.76)
    tr=Matrix.Translation((0,-3.98,2.935))@Matrix.Rotation(angle,4,'X')
    q(T,'855338',(0,0,-.088),(3.74,1.756,.142),.83,tr)
    q(R,'53636d',(0,0,-.012),(3.8,1.778,.024),.99,tr)
    for j in range(11):
        x=-1.884+j*.3768
        q(R,'667788',(x,0,.016),(.024,1.768,.035),.89,tr)
        if j%2==0:q(T,'926241',(x*.96,.012,-.163),(.06,1.638,.064),.88,tr)
    q(R,'455565',(0,-4.833,2.783),(3.80,.067,.094),.96)
    q(R,'90989a',(0,-4.853,2.815),(3.8,.039,.019))
    q(R,'657684',(0,-3.146,3.069),(3.78,.127,.136),.85)
    for s in (-1,1):
        q(T,HONEY,(s*1.867,.017,-.099),(.055,1.743,.113),.90,tr)
        q(R,'465461',(s*1.868,.017,-.034),(.067,1.773,.071),.92,tr)
    # The hung gable plaque is clear of the canopy at visitor eye level.
    for side in (-1,1):
        q(R,IRON,(side*.965,-3.226,3.39),(.052,.272,.234))
        b.beam(R,IRON,(side*.966,-3.123,3.617),(side*.966,-3.367,3.377),.041,.046)
    b.panel(T,'61412d',0,-3.405,3.387,2.872,.096,.542,.020,.88)
    b.panel(R,'8d7147',0,-3.431,3.387,2.822,.037,.502,.009,.91)
    _plate(b,0,-3.435,3.387,2.769,.479,(2,2,1021,178))
    for s in (-1,1):
        # Small wall sconces: frosted diffuser under a folded blue-grey cap.
        x=1.286*s
        q(R,IRON,(x,-3.16,2.183),(.097,.136,.288))
        q(R,'636766',(x,-3.247,2.304),(.217,.206,.052))
        q(T,'ffe4b2',(x,-3.246,2.172),(.151,.143,.224),(.74,1.15),skip=(4,5))
        # Blue-grey mullions protect the two existing frosted-glass faces.
        q(R,IRON,(x,-3.318,2.183),(.149,.011,.012),skip=(1,2,3))
        q(R,IRON,(x,-3.246,2.054),(.18,.172,.027))
        for sign in (-1,1):
            q(R,SLATE,(x+sign*.077,-3.317,2.174),(.012,.012,.221))

def _bench(b):
    """Dry-jointed public waiting seat, not fused to the wall."""
    b.at(2.974,-3.645,0,-.013)
    q=b.box
    for s in (-1,1):
        x=s*.676
        for y in (-.161,.165):
            q(R,'434e56',(x,y,.175),(.048,.044,.434),.86)
            q(R,'525c5e',(x,y,.014),(.084,.081,.05),.93)
        q(R,IRON,(x,0,.379),(.058,.46,.063))
        b.beam(R,IRON,(x,.162,.29),(x,.248,.853),.051,.047)
        b.beam(R,IRON,(x,-.164,.388),(x,-.164,.603),.038,.032)
        q(T,WALNUT,(x,.01,.598),(.074,.416,.043),.9)
    q(R,'45545a',(0,.122,.183),(1.394,.055,.05))
    for j in range(5):
        c=('995e3d','a16842','8c5537','af734c','87563d')[j]
        q(T,c,(0,-.186+.093*j,.43),(1.746,.087,.045),1.04)
        for s in (-1,1):
            b.tube(R,'665a46',(s*.676,-.186+.093*j,.448),(s*.676,-.186+.093*j,.456),.008,5,caps=True)
    for j in range(2):
        y=.157+j*.021; z=.635+j*.155
        b.panel(T,'946142' if j==0 else 'ad7248',0,y,z,1.757,.05,.139,.007)
        for s in (-1,1):b.tube(R,'655b50',(s*.68,y-.007,z),(s*.68,y+.004,z),.011,6)
    b.at()

def build():
    b=Builder()
    b.box(M,'867c6e',(0,0,.0675),(8.623,6.187,.295),.82)
    b.box(M,'fff4de',(0,0,3.092),(8.475,6.124,.084),.93)
    for row,(x,y,ang,w,centers,r) in enumerate(((0,-3.10,0,8.64,(-2.52,2.52),.85),
                                                (0,3.10,pi,8.64,(),.85),
                                                (-4.32,0,-pi/2,6.20,(-1.43,1.43),.75),
                                                (4.32,0,pi/2,6.20,(),.75))):
        b.at(x,y,0,ang);_wall(b,w,centers,r,row)
    b.at(); _roof(b); _portal(b); _approach(b); _porch(b); _bench(b)
    objects=b.finish()
    for ob in objects:
        if ob.name.startswith('EXT_Door_') and not ob.name.endswith('_Joinery'):
            name=ob.name.replace('_Glazing','_Joinery').replace('_Folded_metal','_Joinery')
            parent=next(a for a in objects if a.name==name)
            loc=ob.location.copy();ob.parent=parent;ob.location=loc-parent.location
    return objects
