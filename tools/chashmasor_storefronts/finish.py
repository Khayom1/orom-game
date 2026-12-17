"""Offline shop look development. Original panels, paper labels, wood and floor finishes."""
from functools import lru_cache
from PIL import Image,ImageDraw,ImageFont
import numpy as np
import random
from math import sin,cos,pi
def tint(c):return tuple(bytes.fromhex(c)) if isinstance(c,str) else tuple(c)
@lru_cache(maxsize=128)
def fnt(n,serif=False):
    return ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVu'+('Serif' if serif else 'Sans')+'-Bold.ttf',n)
def title(draw,x,y,maxw,h,string,col,serif=False):
    f=fnt(h,serif); b=draw.textbbox((0,0),string,font=f)
    f=fnt(max(6,int(h*min(maxw/max(1,b[2]-b[0]),h/max(1,b[3]-b[1])))),serif)
    b=draw.textbbox((0,0),string,font=f)
    draw.text((round(x-(b[0]+b[2])/2),round(y-(b[1]+b[3])/2)),string,font=f,fill=tint(col))
def edge(d,xy,c,w=1):d.line(xy,fill=tint(c),width=w)
def palette(shop):
    return ('f6f4e3','2e6558','3f7a6b','8faf9b','a6c5b1','d3dfcd','7d8f7f','aeccba') if shop else ('e8d6b6','683a24','a95738','c5824b','efbb7e','c5a27a','815d3c','af8c67')
def final_atlas(A,regions,med):
    rng=np.random.default_rng(557+med)
    R=random.Random(1405+med)
    heights=np.zeros((1024,1024),np.float32)
    rough=np.full((1024,1024),.78,np.float32)
    metals=np.zeros_like(heights)
    ivory,ink,accent,light,gold,pale,clay,wood=palette(med)
    def put(key,img,x,y,height=None,roughness=.76,metal=.0,pad=3):
        A.paste(img,(x,y));w,h=img.size
        regions[key]=((x+pad)/1024,(y+pad)/1024,(x+w-pad)/1024,(y+h-pad)/1024)
        rough[y:y+h,x:x+w]=roughness
        metals[y:y+h,x:x+w]=metal
        if height is not None:heights[y:y+h,x:x+w]=height
    def var(w,h,a,b):
        a=rng.normal(size=(b,a)).astype('f')
        return np.asarray(Image.fromarray(a).resize((w,h),Image.Resampling.BICUBIC))
    def mix(base,D):
        return Image.fromarray(np.clip(np.asarray(base,dtype='f')+D[:,:,None],0,255).astype('uint8'))
    def plane(w,h,c):return Image.new('RGB',(w,h),tint(c))
    def grain(w,h,scale=1):
        return scale*(1.81*var(w,h,6,5)+.68*var(w,h,32,49)+1.4*var(w,h,w,h))
    def plaster(w,h):
        x,y=np.arange(w)[None,:],np.arange(h)[:,None]
        stone=var(w,h,62,94)+.55*var(w,h,20,28)
        base=(.74*var(w,h,19,38)+var(w,h,4,6))
        drip=np.clip(var(w,h,40,4),.12,2.18)*np.exp(-y/126)
        ring=(.31+.69*np.clip(var(w,h,6,7),0,2))*np.exp(-x/14.)+np.exp(-(w-x)/18)
        grit=np.clip(stone-.88,0,6)
        H=.008*(.55*base+grit)+.0062*grain(w,h)+.009*ring
        val=5.24*base+4.55*stone-13.45*drip-12.45*ring+grain(w,h)
        return mix(plane(w,h,'e6e4d9' if med else 'e0c9a5'),val),H
    def cedar(w,h,vertical=False):
        x,y=np.arange(w)[None,:],np.arange(h)[:,None]
        if vertical:x,y=y,x
        fields=var(w,h,18 if vertical else 5,5 if vertical else 18)
        wave=np.sin((x+.85*fields)*1.69+.4*np.sin(y/(h if vertical else w)*14))
        knots=np.zeros((h,w),'f')
        for _ in range(8 if not vertical else 6):
            q=(x-R.randrange(h if vertical else w))**2/R.randrange(7,45)+(y-R.randrange(w if vertical else h))**2/R.randrange(470,1800)
            knots+=np.clip(1-q,0,1)*(3+2*wave)
        rings=np.cos(x*.99+.5*fields+.8*knots)+np.cos(x*.19+2.5*fields+.5*knots)
        d=3.1*wave+5.8*fields+3.5*rings-5.3*knots+grain(w,h)
        joints=np.exp(-((x%(w/5)-(w/5)*.98)/.95)**2)
        idx=(x//(w/5))%3
        d-=14*joints+1.9*idx
        return mix(plane(w,h,'a9b8a1' if med else 'd0a777'),d),.011*d
    def mineral(w,h,tiles):
        img=plane(w,h,'aaa690'); d=ImageDraw.Draw(img);H=np.zeros((h,w),'f')
        for jj in range(tiles):
            sy=round(jj*h/tiles);ey=round((jj+1)*h/tiles)
            ncol=(tiles+1 if tiles!=7 else 3)
            for ii in range(-1,ncol):
                dx=(jj%2)/(2 if tiles!=6 else 7); sx=round((ii+dx)*w/ncol);ex=round((ii+1+dx)*w/ncol)
                ch=R.randrange(-13,22)
                bg='d4d8cb' if med and tiles!=7 else 'b9b3a3' if tiles!=7 else 'b9ac97'
                cs=tint(bg)
                S=lambda o:tuple(min(255,max(0,t+ch+o)) for t in cs)
                rr=3 if tiles==7 else 2
                d.rounded_rectangle((sx+1,sy+1,ex-2,ey-2),radius=rr,fill=S(0),outline=S(-22))
                edge(d,(sx+4,sy+2,ex-5,sy+2),S(16),2);edge(d,(sx+2,sy+5,sx+2,ey-5),S(10))
                edge(d,(sx+4,ey-3,ex-4,ey-3),S(-27))
                if ex>2 and sx<w-2:
                    H[sy+2:ey-3,max(0,sx+2):max(0,min(w,ex-3))]=.214+ch*.001
                for u in range(3):
                    x=R.randint(sx+5,ex-5); y=R.randint(sy+4,ey-5)
                    d.ellipse((x-1,y-1,x+R.randrange(1,3),y+R.randrange(1,3)),fill=S(R.randrange(-18,13)))
        broad=var(w,h,17,20);fine=var(w,h,101,92)
        return mix(img,3.14*broad+2*fine+2.34*grain(w,h)),.72*H+.032*broad+.017*fine
    im,h=plaster(256,256); put('plaster',im,0,296,h,.91)
    im,h=cedar(256,256);put('wood',im,256,296,h,.66)
    im,h=mineral(256,256,7);put('stone',im,512,296,h,.88)
    # Different indoor floors; exterior edge matches paving.
    im,h=mineral(256,256,6 if med else 4);put('tile',im,768,296,h,.48 if med else .57,0.,1)
    # A vertical-grain panel consumes the old 256x112 white pad; reserve the other half for solids.
    im,h=cedar(112,112,True);put('timber',im,768,912,h,.64,0.,2)
    put('solid',plane(144,112,'ffffff'),880,912,None,.71,0.,28)
    # Product rows and individual packs share identical mip-border texels.
    foods=[('ЧОЙ','a45b2a','f0d59a','tea'),('ОБ','37777e','d4e9df','tea'),('НАСИМ','3b6452','c8d591','tea'),('ОРД','99804c','faf1db','wheat'),('ҶАВ','734320','d0af67','wheat'),('АСАЛ','ab5a23','eedb80','bee'),('МУРАББО','752a38','efc99d','fruit'),('ЗАРДОЛУ','9b5929','ffd592','fruit'),('СЕБ','6d6d3b','d4e6ad','fruit'),('ЗИРА','7d5144','ecceb1','wheat'),('НАМАК','627c85','e9e9d7','tea'),('ШАКАР','946949','f0d29f','wheat'),('ЧОЙ','435045','e3d9aa','leaf'),('БОҒ','634756','e0c3c6','fruit'),('НAСК','95583a','ecd2aa','wheat'),('БИРИНҶ','795b4a','f7ead0','wheat')]
    meds=[('БАНД','497e75','dee9dc','plus'),('ДОКА','497c71','e6edda','plus'),('БЕҲДОШТ','54847e','e0ebe5','leaf'),('АФЗОР','647b82','e2e7e6','leaf'),('ПАХТА','786b8d','e4e2ed','leaf'),('БАНД','627a85','eaece5','plus'),('ҲИМОЯ','a16650','ede1d4','plus'),('НИГОҲ','5e7c82','e3e8e7','leaf'),('ПӮСТ','786e53','f1e8d2','leaf'),('БОҒ','587965','e5ebd9','leaf'),('ПЕЧОН','997655','eee5d7','plus'),('БАНД','837455','dbdccf','plus'),('ДАСТ','538056','e1ecd6','leaf'),('САЛОМ','754d59','eadce2','leaf'),('МАТОЪ','427780','e1ebe7','plus'),('ДОКА','69516d','e7dce4','plus')]
    # Unlike the previous solid "picture of many boxes", most products below are true separable pieces.
    for i,(name,ink2,card,shape) in enumerate(meds if med else foods):
        W,H=64,160
        img=plane(W,H,card);d=ImageDraw.Draw(img)
        d.rounded_rectangle((2,2,61,156),radius=2,outline=tint(ink2),width=2)
        d.rectangle((3,3,60,39),fill=tint(ink2))
        d.rectangle((3,43,60,44),fill=tint(ink2))
        title(d,32,23,55,16,name,'fcfaf0',not med)
        d.ellipse((11,51,52,92),fill=tint(ink2))
        col=tint(card)
        if shape=='leaf':
            d.polygon([(17,78),(25,60),(43,55),(43,74),(37,82),(24,84)],fill=col);edge(d,(19,86,39,61),ink2,2)
        elif shape=='fruit':
            d.ellipse((22,61,43,84),fill=col);edge(d,(33,66,35,56),card,3)
        elif shape=='plus':
            d.rounded_rectangle((30,58,35,85),radius=2,fill=col);d.rounded_rectangle((19,69,45,75),radius=2,fill=col)
        elif shape=='bee':
            d.ellipse((20,63,45,81),fill=col)
            for j in range(3):edge(d,(21+j*9,63,26+j*9,81),ink2,3)
        else:
            edge(d,(32,61,32,84),card,2)
            for y in [62,69,76]:
                d.polygon([(31,y+7),(23,y+3),(23,y-3)],fill=col)
                d.polygon([(33,y+5),(41,y+1),(41,y-4)],fill=col)
        for j in range(5):
            wd=R.randrange(15,45);edge(d,(10,100+j*5,10+wd,100+j*5),ink2,1)
        d.rectangle((10,132,29,149),outline=tint(ink2))
        for j in range(20):
            if R.randrange(3):edge(d,(32+j,132,32+j,149),ink2)
        edge(d,(4,155,60,155),ink2)
        put('sku'+str(i),mix(img,grain(64,160,.79)),64*i,552,None,.64+(.04 if med else 0),0.,2)
    # Real-world labels are avoided: fictional names / store categories only.
    # Add a glazed lower magazine strip and four type-safe accents to the tilework.
    for k in range(4):regions['goods'+str(k)]=((256*k+3)/1024,555/1024,(256*(k+1)-3)/1024,709/1024)
    # Cloth seam wear is aligned to the visible awning, with woven pale and earth thread colors.
    crop=A.crop((0,712,512,912))
    yy,xx=np.arange(200)[:,None],np.arange(512)[None,:]
    stripe=np.sin(xx*pi)*0+np.sin(xx*2.428)+np.sin(yy*2.216)*.8
    dirt=-18*np.exp(-(199-yy)/9.2)-10*np.exp(-((xx%32.)/2.0)**2)
    weave=.52*var(512,200,57,19)+.51*stripe
    put('awn',mix(crop,grain(512,200)+dirt+weave*3),0,712,weave*.014,.965)
    rough[712:912,512:768]=.51
    metals[712:912,512:768]=.27
    heights[712:912,512:768]=.044*var(256,200,60,68)
    rough[0:184,:]=.59
    # Small physical trim pigments: dark enough to avoid painted-looking brass glare.
    rough[912:1024,512:768]=.78
    # Actual albedo and compact reusable PBR channels. Channel colors are linear in GLTF.
    ht=np.asarray(Image.fromarray(heights).resize((512,512),Image.Resampling.BILINEAR))
    dx=(np.roll(ht,-1,axis=1)-np.roll(ht,1,axis=1))*.95
    dy=(np.roll(ht,-1,axis=0)-np.roll(ht,1,axis=0))*.95
    nf=1./np.sqrt(dx*dx+dy*dy+1.)
    N=np.uint8(np.clip(np.stack([-dx*nf,-dy*nf,nf],axis=2)*127+128,0,255))
    # Roughness/metal JPEG intentionally unsubsampled. AO from authored cavity colors.
    M=np.uint8(255*np.stack([np.full_like(rough,.96),rough,metals],axis=2))
    return A, Image.fromarray(N),Image.fromarray(M).resize((256,256),Image.Resampling.LANCZOS)

def extra_decals(A,regions,med):
    rng=np.random.default_rng(66+med)
    R=random.Random(215+med)
    def put(key,img,x,y,margin=2):
        A.paste(img,(x,y))
        w,h=img.size
        regions[key]=( (x+margin)/1024,(y+margin)/1024,(x+w-margin)/1024,(y+h-margin)/1024 )
    c='315f53' if med else '623e2c'
    paper='edeede' if med else 'e8d9ba'
    for i,name in enumerate(['БЕҲДОШТ','МОЛИ РӮЗМАРРА'] if med else ['НОНИ ТАРУ ТОЗА','ЧОЙ ВА МЕВА']):
        img=Image.new('RGB',(256,112),tint(paper));d=ImageDraw.Draw(img)
        d.rectangle((5,6,251,106),outline=tint(c),width=2)
        title(d,128,56,233,31,name,c,not med)
        for x in [16,237]:
            d.polygon([(x,15),(x+4,19),(x,24),(x-4,20)],fill=tint(c))
            d.polygon([(x,91),(x+4,95),(x,101),(x-4,95)],fill=tint(c))
        put('side' if i==0 else 'side2',img,256*i,912)
    # Non / bread mesh uses this actual pressed-centre label and finely blistered relief.
    img=Image.new('RGB',(128,112),(229,176,101));d=ImageDraw.Draw(img)
    for i in range(1200):
        x=R.randrange(128);y=R.randrange(112);a=R.randrange(0,4)
        d.ellipse((x-a,y-a,x+a,y+a//2),fill=tint(R.choice(['bd854a','e2ae68','e5bb78','e0aa59','d89e51','f1c984','af6331'])))
    for i in range(8):
        y=round(8.5+13*i);d.arc((10,y-7,117,y+21),200,337,fill=(255,216,143),width=3)
    for i in range(8):
        x=18+12*i;d.ellipse((x-1,84,x+2,88),fill=(126,74,30))
    # Match the package imagery density without paying for a large dedicated material.
    put('bread',img,768,184)
    # Preserve hours panel on the right edge of its existing tile.
    hours=Image.new('RGB',(128,112),tint('eee9d8'));d=ImageDraw.Draw(hours)
    d.rounded_rectangle((3,3,125,109),radius=5,outline=tint(c),width=2)
    title(d,64,34,112,21,'ҲАР РӮЗ',c)
    title(d,64,77,115,19,'08:00 – 20:00',c)
    put('hours',hours,896,184)

    # Clinical pegboard and pharmacy counter laminate; grocery backing is grooved cedar.
    w,h=128,112
    board=Image.new('RGB',(w,h),tint('a8bbaa' if med else 'a76b42')); ink=ImageDraw.Draw(board)
    for j in range(2,h,7):
        for i in range(3,w,7):
            ink.ellipse((i-1,j-1,i+1,j+1),fill=tint('61746a' if med else '795037'))
            ink.point((i,j+2),fill=tint('dce2cf' if med else 'c38858'))
    put('peg',board,512,824,2)
    regions['metal']=((512+3)/1024,(712+3)/1024,(768-3)/1024,(824-3)/1024)
    if med:
        # Side bay titles and slim signposts share the same “БЕҲДОШТ” identity.
        im=Image.new('RGB',(128,112),tint('edf0e5')); d=ImageDraw.Draw(im)
        d.rounded_rectangle((4,5,124,106),radius=6,outline=tint('527e70'),width=3)
        d.rounded_rectangle((7,7,121,24),radius=3,fill=tint('406f60'))
        title(d,64,16,102,10,'ТАМОС', 'edf0e5')
        for yy in [42,56,70,86]:
            d.ellipse((14,yy-3,22,yy+5),fill=tint('6a8b7b'))
            edge(d,(28,yy+1,105,yy+1),'6e8576',1)
        put('notice',im,640,824)
    # A white glass frit in the high-reflection optic is flat color.

    # Small fruit skin strips in the solid-color rect's left side, protecting solid white separately.
    for i in range(4):
        colors=[(199,101,72),(177,190,105),(229,151,62),(193,166,86)]
        img=Image.new('RGB',(29,112),colors[i]); d=ImageDraw.Draw(img)
        for k in range(350):
            x=R.randrange(29);y=R.randrange(112);delta=R.randrange(-33,39)
            d.point((x,y),fill=tuple(max(0,min(255,a+delta)) for a in colors[i]))
        put('fruit'+str(i),img,880+29*i,912,2)
    put('solid',Image.new('RGB',(28,112),(255,255,255)),996,912,10)
