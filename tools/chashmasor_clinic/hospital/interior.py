"""OROM / Chashmasor community hospital. Native static mobile interior.
Blender 4.3, NumPy, Pillow and DejaVu Sans. Artwork, materials and geometry
are coined locally in this file. XY are metres, local Z is above finish floor.
No people, records, interactive care equipment, additional scripts or downloads.
"""
import math, tempfile, random
from math import pi, cos, sin, sqrt
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
import bpy
from mathutils import Vector

FLOOR=.18
X,Y,H=7.68,4.38,3.07
S=1536
ATLAS={
    'floor':(0,0,1152,656),
    **{name:(1152,j*96,1536,(j+1)*96) for j,name in enumerate(('exam','ward','welcome','waiting'))},
    'way':(1152,384,1536,656),
    'orchard':(0,656,832,976),'oak':(832,656,1536,816),'slats':(832,816,1536,976),
    'curtain':(0,976,256,1328),'linen':(256,976,512,1328),'quilt':(512,976,768,1328),
    'seat':(768,976,992,1152),'lamp':(768,1152,992,1328),'plaster':(992,976,1280,1328),
    'clock':(1280,976,1440,1136),'leaf':(1440,976,1536,1136),
    'keys':(1280,1136,1536,1232),'agenda':(1280,1232,1536,1328),
    **{name:(j*384,1328,(j+1)*384,1472) for j,name in enumerate(('blind','lining','pulse','mat'))},
}
COLORS={
 'frost':'#faf9ec','salt':'#ebe9d8','bone':'#d0d1be','sand':'#dbcbb2',
 'cast':'#b4beb3','steel':'#728481','chrome':'#ccd5cb','nickel':'#8d9e9e',
 'night':'#1c353b','coal':'#273336','rubber':'#343e3b','ink':'#172124',
 'jade':'#216464','petrol':'#144e50','mint':'#97bdb1','pale':'#caddd1',
 'sapphire':'#2b6579','blue':'#699898','aqua':'#65a994','navy':'#274f59',
 'saffron':'#d99353','coral':'#c66445','apricot':'#edba80','melon':'#f5dabb',
 'walnut':'#754522','birch':'#d6a271','rim':'#955c34','straw':'#ddb77d',
 'brass':'#a57b43','gold':'#e5b657','moss':'#456349','soil':'#37251d',
 'terra':'#a7573e','pot':'#d38351','clay':'#945139','wood':'#b07749',
 'sheen':'#c5e1dc','azure':'#70a4ba','rimlight':'#d9edeb','glow':'#fff9df',
 'felt':'#405f64','fold':'#b6c8be','smoke':'#64716e','wheat':'#b8945d',
 'chalk':'#e8ebe0','sea':'#397a78','malachite':'#398585','brume':'#bdc5b9'
}
for i,k in enumerate(COLORS):
    u=i%32*48;v=1472+(i//32)*32
    ATLAS[k]=(u,v,u+48,v+32)

def randfield(w,h,sz,gen):
    f=Image.fromarray(gen.standard_normal(sz[::-1]).astype('f4'))
    return np.asarray(f.resize((w,h),Image.Resampling.BICUBIC))

def patina(im,gen,grain=3,blotch=3,coarse=3):
    w,h=im.size; a=np.array(im,dtype='f4')
    n=(randfield(w,h,(w,h),gen)*grain+randfield(w,h,(max(2,w//16),max(2,h//12)),gen)*blotch+randfield(w,h,(9,6),gen)*coarse)
    return Image.fromarray((a+n[:,:,None]).clip(0,255).astype('uint8'))

def timber(w,h,color,seed):
    """Laminar fiber pores, wandering cathedral rings, incidental oil stains."""
    gen=np.random.default_rng(seed)
    y,x=np.mgrid[:h,:w].astype('f4')
    y+=randfield(w,h,(6,4),gen)*min(1.4,h*.043)+randfield(w,h,(4,7),gen)*.69
    cat=np.sqrt(((x-gen.uniform(.22,.87)*w)/(.4*w))**2+((y-gen.uniform(.12,.91)*h)/h)**2*7+.05)
    y+=np.sin(12*cat)*.37
    fy=np.rint((y+h+10)*1.7).astype('i4').clip(0,4*h+49)
    stripe=gen.standard_normal(4*h+50).astype('f4')[fy]
    value=(np.sin(y*(.83+gen.uniform(-.1,.04)))*2.9+np.sin(y*.304)*3.5+
        3*np.sin(cat*32)+stripe*4.1+randfield(w,h,(16,h),gen)*3.2+
        randfield(w,h,(w,h),gen)*1.7+randfield(w,h,(8,5),gen)*3)
    return Image.fromarray((np.array(color,dtype='f4')+value[:,:,None]*np.array([1,.91,.74],dtype='f4')).clip(0,255).astype('uint8'))

def label(d,x,y,t,sz,c,bold=False,anchor='mm',maxw=None):
    def make(size):
        name='DejaVuSans-Bold.ttf' if bold else 'DejaVuSans.ttf'
        for f in ('/usr/share/fonts/truetype/dejavu/'+name,name):
            try: return ImageFont.truetype(f,size)
            except OSError: pass
        raise RuntimeError('Raster signage requires DejaVu Sans.')
    f=make(sz)
    if maxw and d.textlength(t,font=f)>maxw:
        f=make(max(5,int(sz*maxw/d.textlength(t,font=f))))
    d.text((x,y),t,font=f,fill=c,anchor=anchor)

def clockdial():
    im=Image.new('RGB',(384,384),(231,224,204)); d=ImageDraw.Draw(im)
    def end(m,l):
        a=m*2*pi/60; return (192+sin(a)*l,192-cos(a)*l)
    for i in range(60):
        d.line([end(i,179),end(i,158 if i%5==0 else 171)],fill='#302f2a',width=5 if i%5==0 else 2)
        if i%5==0: label(d,*end(i,128),str(i//5 or 12),33,'#30302b',bold=True)
    d.ellipse((5,5,378,378),outline='#695f44',width=6)
    d.ellipse((14,14,369,369),outline='#be985e',width=3)
    d.ellipse((23,23,360,360),outline='#bcb093',width=1)
    d.line([end(50.8,-19),end(50.8,89)],fill='#242a2a',width=12)
    d.line([end(8,-21),end(8,138)],fill='#242a2a',width=8)
    d.line([end(27,-34),end(27,153)],fill='#994034',width=4)
    d.ellipse((182,182,202,202),fill='#6c3525')
    return im


def flooring():
    """Resilient speckled flooring with rounded inlaid circulation strips.
    Contact occlusion is baked here at the final furniture positions to avoid
    depending on ambient occlusion, shadow maps, decals or engine lightmaps.
    """
    w,h=2304,1312
    r=random.Random(45939);im=Image.new('RGB',(w,h),'#cfc8b6')
    d=ImageDraw.Draw(im,'RGBA')
    def p(x,y):return (round((x/X*.5+.5)*(w-16)+8),round((.5-y/Y*.5)*(h-16)+8))
    def rect(x1,y1,x2,y2,c,rad=0):
        d.rounded_rectangle([p(x1,y2),p(x2,y1)],radius=rad,fill=c)
    rect(-8,-4.5,-3.15,-.19,'#c9bba2')
    rect(3.10,-4.5,8,-.19,'#bbccc2')
    rect(-8,-.19,0,4.5,'#c3cabb');rect(0,-.19,8,4.5,'#d4cbb5')
    rect(-6.97,-4.06,6.97,-.48,'#d6cfbb',46)
    rect(-7.1, .24,-.53,4.04,'#d4d1bf',40)
    rect(.5,.26,7.19,4.0,'#ded6c1',40)
    for x in [1.45,3.85,6.25]:
        rect(x-.86,1.56,x+.95,4.46,'#bacec2',44)
        rect(x-.83,1.60,x+.92,4.46,'#c9d6c9',40)
    rect(-7.92,2.8,-4.56,4.5,'#afc7bb',45)
    for y in (4.01,-4.01):
        for a,b in ((-7.24,-1.16),(1.16,7.24)):
            rect(a,y-.012,b,y+.012,'#8ba199')
    for i in (-1,1):
        route=[p(.78*i,-4.5),p(.78*i,-2.49),p(2.26*i,-1.04),p(2.26*i,.63)]
        d.line(route,'#719d91',12,joint='curve')
        d.line([(x+i*12,y) for x,y in route],'#f2debb',4,joint='curve')
        d.line([p(.97*i,-.28),p(2.74*i,-.28)],'#769587',6)
        for t in (-3.85,-3.41,-2.96):
            x,y=p(i*.61,t)
            d.polygon(((x,y-10),(x+10,y),(x,y+10),(x-10,y)),fill='#9ba99b')
    for i in range(-12,13):
        x=p(i*.6,0)[0]
        d.line((x,0,x,h),(69,76,67,72),2);d.line((x+2,0,x+2,h),(252,246,223,102),1)
    for j in range(-7,8):
        y=p(0,j*.6)[1]
        d.line((0,y,w,y),(62,66,60,61),2);d.line((0,y+2,w,y+2),(255,247,222,82),1)
    for _ in range(50000):
        x=r.randrange(w); y=r.randrange(h)
        c=r.choice(((68,76,68,53),(255,251,235,123),(154,122,72,61),(70,88,83,62)))
        d.polygon(((x,y+2),(x+1,y-1),(x+r.randint(2,5),y)),fill=c)
    im=patina(im,np.random.default_rng(127),4,2,1.8)
    a=np.asarray(im,dtype='f4').copy()
    def contact(boxes,blur):
        mask=Image.new('L',(w,h)); pd=ImageDraw.Draw(mask)
        for x1,y1,x2,y2,val in boxes:
            pd.rounded_rectangle([p(x1,y2),p(x2,y1)],radius=9,fill=val)
        a[:]*=1-np.asarray(mask.filter(ImageFilter.GaussianBlur(blur)),dtype='f4')[:,:,None]/255
    base=[(-6.21,-2.39,-3.25,-1.72,132),(-6.76,-.76,-3.34,-.22,126),
        (-7.35,-4.01,-7.00,-3.71,132),(7.05,-.87,7.45,-.44,127),
        (-7.63,.35,-7.1,1.8,114),(-.95,3.57,-.18,4.3,135)]
    wall=[(-7.8,-.247,-2.66,-.05,172),(-1.04,-.24,1.04,-.05,142),(2.67,-.247,7.72,-.05,155),
        (-.09,-.18,.09,4.53,156)]
    cast=[(-5.57,-1.59,-4.92,-.87,56),(3.07,-1.05,6.71,-.31,67),(4.13,-4.23,7.05,-3.53,72),
         (3.15,-4.13,3.89,-3.58,90),(-6.97,3.08,-4.89,3.92,94),(-4.13,2.16,-2.67,2.84,71),
         (-3.71,2.89,-3.13,3.57,62),(-3.71,1.21,-3.13,1.78,62)]
    legs=[]
    for x in [1.45,3.85,6.25]:
        cast+=[(x-.5,1.91,x+.51,4,98),(x+.62,3.51,x+1.06,4.01,97)]
        for xx in (x-.391,x+.391):
            for y in (2.11,3.82):legs.append((xx-.08,y-.092,xx+.08,y+.092,149))
    for x,n,y in [(4.885,5,-.698),(5.575,4,-3.859)]:
        for i in [-1,1]:
            for j in [-1,1]:
                xx=x+i*(n*.71/2-.28); yy=y+j*.206
                legs.append((xx-.067,yy-.066,xx+.067,yy+.066,137))
    # Distinct feet and recessed plinth contacts survive unshadowed mobile lighting.
    for x,y in [(-5.244,-1.224),(-3.41,3.239),(-3.41,1.488)]:
        for i in (-1,1):
            for j in (-1,1):
                u=x+i*.216; v=y+j*.221
                legs.append((u-.066,v-.065,u+.066,v+.065,179))
    for x in (-6.712,-5.128):
        for y in (3.197,3.823):legs.append((x-.112,y-.066,x+.112,y+.066,170))
    base += [(-4.034,2.184,-3.646,2.765,144),(-2.825,2.189,-2.717,2.767,151),
             (-3.34,-2.36,-3.212,-1.726,147),(-7.604,.345,-7.076,1.77,179)]
    cast += [(-6.838,3.11,-5.014,3.913,137),(-4.064,2.09,-2.676,2.87,102),
             (-3.707,1.186,-3.106,1.809,95),(-3.73,2.904,-3.11,3.58,91)]
    contact(base+cast+wall,30)
    contact(wall+base+legs,7)
    contact(legs,3)
    yy,xx=np.mgrid[:h,:w].astype('f4')
    edge=np.minimum(np.minimum(xx,w-1-xx),np.minimum(yy,h-1-yy))
    a*=1-.29*np.exp(-edge[:,:,None]/26)
    return Image.fromarray(a.clip(0,255).astype('u1'))

def orchard():
    """An original three-panel print of an apricot orchard below the ridge."""
    w,h=1664,640; r=random.Random(1283)
    im=Image.new('RGB',(w,h));d=ImageDraw.Draw(im,'RGBA')
    for j in range(h):
        u=min(1,j/375)
        d.line((0,j,w,j),(int(113+u*124),int(166+u*60),int(170+u*14)))
    d.ellipse((1121,75,1291,245),fill='#edbb72')
    d.ellipse((1135,89,1277,231),fill='#f6d894')
    def hills(a,c,jitter):
        line=[]
        for (x,y),(u,v) in zip(a,a[1:]):
            for q in range(x,u,4):
                line.append((q,y+(q-x)/(u-x)*(v-y)+r.gauss(0,jitter)))
        d.polygon([(-10,h)]+line+[(1690,h)],fill=c)
    hills([(0,142),(130,207),(300,131),(390,205),(594,82),(673,160),(741,124),
         (965,277),(1060,206),(1123,240),(1364,114),(1622,240),(1674,190)],'#698d90',4)
    for x,y,q in [(300,131,57),(594,82,94),(741,124,58),(1364,114,72)]:
        d.polygon([(x-q*1.55,y+q),(x,y-2),(x+q*1.1,y+q),(x+.13*q,y+.7*q),
          (x-.27*q,y+.85*q),(x-.03*q,y+.5*q),(x-.73*q,y+.73*q)],fill='#f2eed4')
        d.polygon([(x,y),(x+q*1.19,y+q),(x+.25*q,y+.63*q),(x+.23*q,y+.71*q)],fill='#c7d3c5')
    hills([(0,173),(301,255),(387,221),(559,309),(728,284),(902,350),(1281,247),(1673,318)],'#416e70',2.1)
    hills([(0,281),(355,366),(412,348),(864,449),(1206,344),(1354,369),(1673,282)],'#2e5d57',2)
    hills([(0,332),(355,395),(736,472),(1394,377),(1674,328)],'#ddac5f',.8)
    for i in range(18):
        o=i*22
        d.line([(0,o+349),(689,o+474),(1186,o+427),(1670,o+359)],r.choice(['#96743e','#b78344','#efc175']),width=r.randrange(3,12))
    d.polygon([(839,415),(892,415),(729,470),(846,489),(1120,544),(883,640),(610,640),(840,564),(660,495),(640,464)],fill='#e9d3a1')
    for i in range(70):
        x=r.randrange(0,1661)
        if abs(x-776)<98:continue
        y=438+r.randrange(8,185);scale=(y-350)/200
        tall=r.uniform(21,87)*scale
        d.line((x,y,x-2,y-tall),fill='#5f4633',width=6)
        for j in range(9):
            xx=x+r.gauss(0,13*scale); yy=y-tall+r.gauss(0,9*scale)
            q=scale*r.uniform(6,15)
            d.ellipse((xx-q,yy-q,xx+q,yy+q),fill=r.choice(['#77834e','#346153','#3e7962','#a3a055','#e9ac4b']))
    for x,i in [(62,1),(1636,-1)]:
        d.line([(x-i*5,692),(x+43*i,400),(x-i*22,159)],'#463b29',width=34)
        for j in range(12):
            y=365-j*26; u=x+r.randint(94,435)*i;v=y-r.randint(97,261)
            d.line([(x+21*i,y),(u-i*65,v+62),(u,v)],'#58472b',width=r.randint(4,11))
            for _ in range(54):
                a=r.gauss(0,52)+u;b=r.gauss(0,31)+v;q=r.randint(3,12)
                d.ellipse((a-q,b-q,a+q,b+q),r.choice(['#d58241','#e6a247','#6e8139','#526b41','#2d5949','#e9b863']))
    return patina(im,np.random.default_rng(543),10,7,5)

def pulse_path(d,x,y,s,c,w):
    pts=[(-53,0),(-28,0),(-19,-9),(-10,9),(0,-27),(12,21),(23,-5),(30,0),(53,0)]
    d.line([(x+a*s,y+b*s) for a,b in pts],c,width=w,joint='curve')

def signage(n,t):
    im=Image.new('RGB',(768,192),'#175257');d=ImageDraw.Draw(im,'RGBA')
    for i in range(190):d.line((0,i,766,i),(20,85,82,round(i*.45)))
    d.rectangle((12,12,756,178),outline='#8cb5a3',width=3)
    d.line((29,161,739,161),'#e1b271',width=5)
    d.rounded_rectangle((33,34,155,147),radius=23,fill='#b1d2bb')
    if n<2:
        label(d,94,88,'0'+str(n+1),59,'#164648',True)
    elif n==2:
        pulse_path(d,94,91,.96,'#11484d',7)
    else:
        d.ellipse((80,47,105,72),fill='#19474a')
        d.line([(90,78),(98,105),(124,105),(131,131)],'#19474a',13,joint='curve')
        d.line([(62,75),(74,119),(112,119)],'#19474a',7,joint='curve')
    label(d,454,89,t,77,'#fff7de',True,maxw=531)
    return im
def wayfinder():
    im=Image.new('RGB',(768,544),'#f0e8d1');d=ImageDraw.Draw(im)
    d.rectangle((10,10,758,534),outline='#957345',width=7)
    d.rectangle((28,28,740,160),fill='#215b5c')
    pulse_path(d,123,94,1.21,'#c4dcc6',10)
    label(d,455,91,'БЕМОРХОНА',56,'#faedd3',True,maxw=500)
    for i,(t,side) in enumerate((('Қабулгоҳ',-1),('Муоина',-1),('Палата',1),('Интизорӣ',1))):
        y=210+85*i
        label(d,384,y,t,46,'#205456',True,maxw=430)
        x=384+side*278
        d.line((x-35*side,y,x+35*side,y),'#a9562b',8)
        d.line([(x+11*side,y-20),(x+35*side,y),(x+11*side,y+20)],'#a9562b',8)
        if i<3:d.line((52,y+40,718,y+40),'#abbbac',3)
    return im

def texture():
    gen=np.random.default_rng(522)
    import details
    details.register()
    atlas=Image.new('RGB',(S,details.H),'#bcba9f')
    def put(slot,im):
        x,y,u,v=ATLAS[slot]
        if im.size!=(u-x,v-y):
            im=im.resize((u-x,v-y),Image.Resampling.LANCZOS)
            if slot in ('orchard','clock','exam','ward','welcome','waiting','way'):
                im=im.filter(ImageFilter.UnsharpMask(1,55,3))
        atlas.paste(im,(x,y))
    put('floor',flooring());put('orchard',orchard());put('clock',clockdial());put('way',wayfinder())
    for n,(slot,t) in enumerate([('exam','МУОИНА'),('ward','ПАЛАТА'),('welcome','ҚАБУЛГОҲ'),('waiting','ИНТИЗОРӢ')]):
        put(slot,signage(n,t))
    put('oak',timber(704,160,(188,132,81),806))
    im=timber(160,704,(169,108,60),127).transpose(Image.Transpose.ROTATE_90);d=ImageDraw.Draw(im,'RGBA')
    for j in range(35):
        a=8+j*20
        d.rectangle((a,0,a+5,161),(35,8,0,139));d.line((a+6,0,a+6,160),(255,217,158,133),2)
    for y in range(32):
        d.line((0,y,704,y),(28,8,4,int(114*math.exp(-y/11))))
        d.line((0,160-y,704,160-y),(35,7,5,int(122*math.exp(-y/10))))
    put('slats',im)
    for k,col in [('curtain',(154,191,179)),('linen',(234,235,218)),('quilt',(94,152,151)),('plaster',(230,224,203)),
         ('seat',(69,124,123)),('lamp',(242,240,219)),('lining',(171,195,179)),('mat',(71,94,89))]:
        x0,y0,x1,y1=ATLAS[k];w=x1-x0;h=y1-y0
        y,x=np.mgrid[:h,:w].astype('f4'); u=x/w; v=y/h
        side=np.minimum(x,w-1-x);top=np.minimum(y,h-1-y);edge=np.minimum(side,top)
        if k=='curtain':
            a=2*pi*(7*u+.058*np.sin(8*v-2*u)+.016*np.sin(21*v))
            z=17*np.cos(a)+6*np.sin(2*a)-9*np.exp(-edge/8)-5*np.exp(-top/24)
        elif k in ('linen','quilt'):
            a=u*57+v*11+2.4*np.sin(7*u+9*v)+np.sin(v*24)
            z=(14*np.sin(a)+5*np.sin(a*2)+9*np.sin(v*72+u*22))*np.exp(-edge/33)
            z+=-28*np.exp(-edge/9)+np.sin(u*16+v*19)*2+randfield(w,h,(8,15),gen)*2
            if k=='quilt':
                z+=4*np.sin(v*pi*26)+3*np.sin(u*pi*10)-11*((y%27<=1)|(x%50<=1))
        elif k=='plaster':
            z=-30*np.exp(-edge/12)-17*np.exp(-y/38)+8*np.sin(v*3)
        elif k in ('seat','lamp'):
            z=-57*np.exp(-edge/12)+5*np.sin(u*3)+8*np.sin(v*3)
        elif k=='lining':
            z=-28*np.exp(-top/15)-6*np.exp(-edge/5)-18*((x-4)%53<1)+10*((x-5)%53<1)
        elif k=='mat':
            z=11*np.sin(x*pi/2)-24*np.exp(-edge/9)
        im=Image.fromarray((np.array(col)+z[:,:,None]).clip(0,255).astype('u1'))
        d=ImageDraw.Draw(im,'RGBA')
        if k=='curtain':
            for j in [13,17,59,284,297,333,337]:
                d.line((0,j,w,j),(64,107,107,157),2);d.line((0,j+2,w,j+2),(250,248,226,162),1)
            for i in range(16):d.ellipse((i*16+1,10,i*16+8,17),fill=(31,62,62,189))
            for j in range(22,57,5):
                for i in range(0,w,5):d.point((i,j),(51,101,92,172))
        elif k=='quilt':
            for j in [26,32,315,323]:
                d.line((0,j,w,j),(222,234,213,157),3)
            for j in range(15,335,10):
                d.line((14,j,14,j+4),(219,225,202,111));d.line((240,j,240,j+4),(219,225,202,111))
        elif k=='seat':
            d.rounded_rectangle((11,11,w-12,h-12),radius=14,outline=(212,232,214,81),width=2)
            d.rounded_rectangle((14,14,w-15,h-15),radius=11,outline=(11,51,50,118),width=1)
        elif k=='lamp':
            for i in range(8,w-4,5):d.line((i,4,i,h-5),(171,166,144,55),2)
        elif k=='mat':
            d.rectangle((12,12,w-13,h-13),outline='#bbc5ab',width=2)
            d.rectangle((16,16,w-17,h-17),outline='#2c4741',width=2)
            for x in [49,120,192,263,334]:
                for q,col in [(26,'#9ba99b'),(21,'#284846'),(15,'#9ba99b'),(10,'#405b56')]:
                    d.polygon([(x-q,72),(x,72-q),(x+q,72),(x,72+q)],fill=col)
        put(k,patina(im,gen,2.8 if k!='mat' else 6,1.7,1.4))
    a=Image.new('RGB',(96,160),'#466b41');d=ImageDraw.Draw(a,'RGBA')
    d.polygon([(48,0),(48,160),(96,160),(96,0)],fill='#719249')
    for i in range(22):
        y=i*7;d.line((1,y,48,y+25,95,y),(197,212,147,108),1)
    d.line((48,0,48,160),'#bacc82',2);put('leaf',patina(a,gen,4,4,4))
    a=Image.new('RGB',(256,96),'#172627');d=ImageDraw.Draw(a)
    for j in range(5):
        for i in range(15):
            x=9+i*16;y=8+16*j
            d.rectangle((x,y,x+12,y+12),fill='#566868',outline='#788481',width=1)
    d.rectangle((68,72,160,84),fill='#536967');put('keys',a)
    a=Image.new('RGB',(256,96),'#eee5cf');d=ImageDraw.Draw(a)
    d.rectangle((10,10,245,85),outline='#ac9371',width=2)
    d.line((127,10,127,85),'#987f56',4)
    for x in (15,132):
        for i in range(7):
            d.line((x,22+i*8,x+108,22+i*8),'#b6b29f',1)
    put('agenda',a)
    a=Image.new('RGB',(384,144),'#e3d6b9');d=ImageDraw.Draw(a)
    for i in range(0,145,7):
        d.line((0,i,384,i),'#ad9c7d',2);d.line((0,i+2,384,i+2),'#f4ecd0',1)
    for i in (39,343):d.line((i,0,i,144),'#e9e4d0',4)
    put('blind',patina(a,gen,3,1.6,1.7))
    a=Image.new('RGB',(384,144),'#1f5958');d=ImageDraw.Draw(a)
    for i in range(0,385,24):
        d.line((i,0,i+72,72,i,144),'#2a6561',1)
    d.rectangle((9,9,374,134),outline='#c6d7b8',width=2)
    d.line((32,72,92,72),'#f3d199',4);d.line((292,72,352,72),'#f3d199',4)
    pulse_path(d,192,72,1.9,'#f6d99d',5);put('pulse',a)
    for k,c in COLORS.items():put(k,patina(Image.new('RGB',(48,32),c),gen,1,1,1.5))
    details.decals(put)
    return atlas

def surface():
    img=texture()
    with tempfile.TemporaryDirectory(prefix='chashmasor_ward_') as folder:
        path=Path(folder)/'OROM_HospitalInterior.jpg'
        img.save(str(path),quality=92,optimize=True,subsampling=0)
        tex=bpy.data.images.load(str(path),check_existing=False)
        tex.pack();tex.filepath_raw='//OROM_HospitalInterior.jpg'
    m=bpy.data.materials.new('Chashmasor | daylight • timber, ceramic, fabric')
    m.use_nodes=True;m.use_backface_culling=False
    nt=m.node_tree;bs=nt.nodes.get('Principled BSDF')
    node=nt.nodes.new('ShaderNodeTexImage');node.image=tex;node.location=(-420,260)
    nt.links.new(node.outputs['Color'],bs.inputs['Base Color'])
    bs.inputs['Roughness'].default_value=.63
    return m
def rect(slot,u,v):
    a,b,c,d=ATLAS[slot]; pad=9 if slot in COLORS else 4
    return ((a+pad+u*(c-a-2*pad))/S,1-(d-pad-v*(d-b-2*pad))/(S+384))
Q=((0,0),(1,0),(1,1),(0,1))
class Batch:
    """Shared static geometry. All local z are above the finish floor."""
    def __init__(self):
        self.v=[]; self.faces=[]; self.uv=[]; self.smooth=[]; self.pose()
    def pose(self,x=0,y=0,z=0,angle=0):
        self.off=(x,y,z); self.ori=(cos(angle),sin(angle))
    def add(self,pts):
        a=len(self.v)
        x,y,z=self.off; c,s=self.ori
        self.v.extend([(x+u*c-v*s,y+u*s+v*c,z+w) for u,v,w in pts])
        return list(range(a,len(self.v)))
    def face(self,ids,slot,uv=Q,smooth=False):
        assert len(ids)==len(uv)
        self.faces.append(tuple(ids));self.smooth.append(smooth)
        self.uv.extend(rect(slot,u,v) for u,v in uv)
    def quad(self,pts,slot,uv=Q):
        self.face(self.add(pts),slot,uv)
    def put(self,name,mat,x=0,y=0,ang=0):
        name='INT_Hospital / '+name
        me=bpy.data.meshes.new(name)
        me.from_pydata(self.v,[],self.faces)
        me.update()
        layer=me.uv_layers.new(name='UVMap')
        layer.data.foreach_set('uv',np.array(self.uv,dtype='f4').ravel())
        me.polygons.foreach_set('use_smooth',np.array(self.smooth,dtype=np.bool_))
        assert not me.validate(verbose=True),name
        me.materials.append(mat)
        return place(name,me,x,y,ang)
    def box(self,cen,size,slot,top=None,swap=False,buried=()):
        x,y,z=cen; w,d,h=(t/2 for t in size)
        v=self.add([(x+i*w,y+j*d,z+k*h) for k in (-1,1) for i,j in ((-1,-1),(1,-1),(1,1),(-1,1))])
        # Sides 0..3 circle front-right-rear-left; 4 and 5 are lid and sole.
        if 5 not in buried:self.face(v[3::-1],slot)
        if 4 not in buried:self.face(v[4:],top or slot,((1,0),(1,1),(0,1),(0,0)) if swap else Q)
        for i in range(4):
            if i in buried:continue
            j=(i+1)%4; self.face((v[i],v[j],v[j+4],v[i+4]),slot)
    def rod(self,b,e,r,col,n=5,r2=None,caps=True,smooth=True):
        a=Vector(b); z=Vector(e); axis=(z-a).normalized()
        u=axis.cross(Vector((1,0,0)) if abs(axis[0])<.8 else Vector((0,1,0))).normalized()
        v=axis.cross(u)
        def ring(i):return cos((i+.5)*2*pi/n)*u+sin((i+.5)*2*pi/n)*v
        q=self.add([a+ring(i)*r for i in range(n)])
        p=self.add([z+ring(i)*(r if r2 is None else r2) for i in range(n)])
        # Share longitudinal rings: map a single wrapped strip instead of
        # resetting the UV rectangle on every side of thin steel tubing.
        for i in range(n):
            j=(i+1)%n
            uv=((i/n,0),((i+1)/n,0),((i+1)/n,1),(i/n,1))
            self.face((q[i],q[j],p[j],p[i]),col,uv,smooth)
        if caps:
            uv=[(.5+.5*cos((i+.5)*2*pi/n),.5+.5*sin((i+.5)*2*pi/n)) for i in range(n)]
            if caps!='end':self.face(q[::-1],col,uv[::-1])
            if caps!='start':self.face(p,col,uv)
    def board(self,c,size,slot,border='rim',corner=.024):
        """A rolled-edge solid slab, plan and bevel visible at grazing angles."""
        x,y,z=c; sx,sy,sz=size; a=sx/2; b=sy/2; h=sz/2; f=corner
        uv=[]; top=[]; rim=[]; base=[]
        for xx,yy in [(-a+f,-b),(a-f,-b),(a,-b+f),(a,b-f),(a-f,b),(-a+f,b),(-a,b-f),(-a,-b+f)]:
            top.append((x+xx*(1-.005/a),y+yy*(1-.005/b),z+h))
            rim.append((x+xx,y+yy,z+h-.005))
            base.append((x+xx,y+yy,z-h))
            uv.append((.5+xx/sx,.5+yy/sy))
        u=self.add(top); v=self.add(rim); w=self.add(base)
        self.face(u,slot,uv); self.face(w[::-1],border,uv[::-1])
        for i in range(8):
            j=(i+1)%8
            self.face((v[i],v[j],u[j],u[i]),border)
            self.face((w[i],w[j],v[j],v[i]),border)
    def front(self,x,y,z,w,h,slot,uv=Q):
        self.quad([(x-w/2,y,z-h/2),(x+w/2,y,z-h/2),(x+w/2,y,z+h/2),(x-w/2,y,z+h/2)],slot,uv)
    def frame(self,x,y,z,w,h,t,c):
        for s in (-1,1):
            self.box((x+s*(w-t)*.5,y,z),(t,t,h-2*t),c,buried=(4,5))
            self.box((x,y,z+s*(h-t)*.5),(w,t,t),c)
    def round_sign(self,x,y,z,r,slot,n=24):
        uv=[(.5+.5*cos(i*2*pi/n),.5+.5*sin(i*2*pi/n)) for i in range(n)]
        ids=self.add([(x+r*(u*2-1),y,z+r*(v*2-1)) for u,v in uv]);self.face(ids,slot,uv)
def place(name,me,x=0,y=0,ang=0):
    ob=bpy.data.objects.new(name,me)
    bpy.context.collection.objects.link(ob)
    ob.location=(x,y,FLOOR);ob.rotation_euler.z=ang
    return ob


def soft(g,x,y,z,w,d,h,slot,edge,puff=.022,slope=0,seed=0):
    """Rolled fabric rim, piped welt and a soft crown, using one atlas sample."""
    a=w/2;b=d/2;r=min(.078,a*.24,b*.3)
    profile=[(-a+r,-b),(a-r,-b),(a-.25*r,-b+.25*r),(a,-b+r),
             (a,b-r),(a-.25*r,b-.25*r),(a-r,b),(-a+r,b),(-a+.25*r,b-.25*r),
             (-a,b-r),(-a,-b+r),(-a+.25*r,-b+.25*r)]
    rings=[]; tex=[]
    for j,(sc,zc) in enumerate(((.94,0),(1,h*.28),(1,h*.71),(.935,h*.95),(.65,h+puff*.6))):
        pts=[];uv=[]
        for i,(u,v) in enumerate(profile):
            xx=u*sc;yy=v*sc
            ripple=puff*.22*sin(i*4.71+seed)
            pts.append((x+xx,y+yy,z+zc+slope*yy+(ripple if j>=2 else 0)))
            uv.append((.5+xx/w,.5+yy/d))
        ids=g.add(pts)
        rings.append(ids);tex.append(uv)
        if not j:continue
        for i in range(len(ids)):
            q=(i+1)%len(ids)
            inds=[rings[-2][i],rings[-2][q],ids[q],ids[i]]
            if j>=3:
                g.face(inds,slot,[tex[-2][i],tex[-2][q],uv[q],uv[i]],True)
            else:
                g.face(inds,edge,[(i/12,0),((i+1)/12,0),((i+1)/12,1),(i/12,1)],True)
    c=g.add([(x,y,z+h+puff)])[0]
    for i in range(12):
        q=(i+1)%12
        g.face([ids[i],ids[q],c],slot,[uv[i],uv[q],(.5,.5)],True)
    g.face(rings[0][::-1],edge,tex[0][::-1])

def plaque(g,x,y,z,w,h,k,frame='rim'):
    g.box((x,y-.024,z),(w,.048,h),frame,buried=(2,))
    g.front(x,y-.05,z,w-.018,h-.018,k)

def bloom(g,x,y,z,s,seed,n=10):
    g.pose(x,y,z); r=random.Random(seed)
    g.rod((0,0,.004*s),(0,0,.05*s),.2*s,'terra',10,.215*s,caps='end')
    g.rod((0,0,.049*s),(0,0,.39*s),.16*s,'clay',12,.232*s,caps=False)
    g.rod((0,0,.33*s),(0,0,.414*s),.239*s,'pot',12,.245*s,caps='end')
    g.rod((0,0,.413*s),(0,0,.42*s),.213*s,'soil',12,caps='end')
    for i in range(n):
        t=2.4*i+r.uniform(-.25,.25);u,v=cos(t),sin(t);w=r.uniform(.046,.12)*s
        h=(.71+i/n*.81+r.uniform(-.043,.05))*s
        far=(.39-.194*i/n+r.uniform(-.037,.041))*s
        g.rod((u*.082*s,v*.082*s,.4*s),(u*.26*far,v*.26*far,h-.26*s),.006*s,'moss',4,caps=False)
        vert=[]
        for t,ww,off in ((.24,.08,-.27),(.55,1,-.085),(.86,.62,0),(1.,.099,-.041)):
            vert.extend([(u*t*far-v*w*j*ww,v*t*far+u*w*j*ww,h+off*s+.034*s*ww*(not j)) for j in (-1,0,1)])
        ids=g.add(vert)
        for a in range(3):
            for k in (0,1):
                q=3*a+k
                g.face([ids[q],ids[q+3],ids[q+4],ids[q+1]],'leaf',[(k/2,a/3),(k/2,(a+1)/3),((k+1)/2,(a+1)/3),((k+1)/2,a/3)],True)

def rail(g,L,h):
    g.box((0,-.008,h/2),(L,.016,h),'lining',buried=(2,4,5))
    g.box((0,-.021,.06),(L+.005,.036,.12),'petrol',buried=(2,5))
    g.box((0,-.022,h),(L,.044,.046),'oak',buried=(2,))
    g.box((0,-.034,h-.067),(L,.022,.028),'sea',buried=(2,))

def envelope(g):
    g.pose()
    g.box((0,0,-.0125),(2*X,2*Y,.025),'brume',top='floor',buried=(5,))
    g.box((0,-3.926,.003),(1.69,.735,.006),'felt',top='mat',buried=(5,))
    # The exterior shell owns all perimeter windows, lintels, sills and ceiling.
    for x,y,a,L in [(0,Y,0,2*X-.04),(X,0,-pi/2,2*Y-.04),(-X,0,pi/2,2*Y-.04),
                   (-4.365,-Y,pi,6.59),(4.365,-Y,pi,6.59)]:
        g.pose(x,y,0,a);rail(g,L-(.066 if abs(x)==X else 0),.669)
        if abs(x)==X:L-=.155
        g.box((0,-.034,H-.065),(L,.062,.128),'bone',buried=(2,4))
        g.box((0,-.047,H-.123),(L+.006,.080,.034),'salt',buried=(2,4))
    for x,sx in [(-5.19,4.98),(0,2),(5.19,4.98)]:
        g.pose()
        g.box((x,-.15,H/2),(sx,.15,H),'plaster',buried=(1,3,4,5))
        for a,y in [(0,-.225),(pi,-.075)]:
            g.pose(x,y,0,a);rail(g,sx-(.105 if x else .043),.986)
            g.box((0,-.019,H-.049),(sx,.04,.096),'bone',buried=(2,4))
    g.pose()
    g.box((0,2.152,H/2),(.14,4.454,H),'plaster',buried=(0,2,4,5))
    for x in (-.07,.07):
        g.pose(x,2.15,0,math.copysign(pi/2,x))
        rail(g,4.349,.989)
    for x in (-1.85,1.85):
        g.pose(x,-.15,0)
        g.box((0,0,2.73),(1.7,.15,.68),'plaster',buried=(1,3,4,5))
        for k in (-1,1):
            g.box((k*.908,0,1.199),(.096,.236,2.398),'oak',buried=(4,5))
            g.box((k*.872,0,1.196),(.034,.251,2.392),'jade',buried=(4,5))
            g.box((k*.908,0,.196),(.11,.259,.392),'steel',buried=(4,5))
            g.box((k*.907,0,.389),(.114,.264,.022),'chrome')
        g.box((0,0,2.433),(1.904,.238,.072),'oak')
        g.box((0,0,2.407),(1.734,.253,.034),'jade')
        plaque(g,0,-.075,2.721,1.64,.394,'exam' if x<0 else 'ward','petrol')
    # Two-way signage and timber ribs rising up the landing spine.
    g.pose(0,-.225,0)
    g.box((0,-.014,1.998),(1.63,.026,1.985),'oak',buried=(2,))
    g.front(0,-.029,1.995,1.627,1.973,'slats')
    plaque(g,0,-.03,1.64,1.32,.906,'way','walnut')
    g.rod((0,-.029,2.515),(0,-.102,2.515),.285,'petrol',32,caps='start')
    g.round_sign(0,-.103,2.515,.264,'clock',32)
    g.pose(-5.12,-.225,0)
    g.box((0,-.021,1.962),(3.37,.038,1.95),'jade',buried=(2,))
    for k in (-1,1):
        g.front(k*1.42,-.043,1.97,.481,1.92,'slats')
        g.box((k*1.17,-.045,1.96),(.027,.033,1.953),'apricot')
    plaque(g,0,-.044,1.998,2.09,.514,'welcome','brass')
    for z in (1.584,2.4):g.box((0,-.05,z),(1.72,.02,.016),'mint',buried=(2,))
    g.pose(5.14,-.225,0)
    plaque(g,0,0,2.684,1.67,.403,'waiting','petrol')
    for n in range(3):
        x=(n-1)*1.242
        g.box((x,-.026,1.766),(1.186,.051,1.135),'oak',buried=(2,))
        g.front(x,-.054,1.766,1.121,1.07,'sand')
        u=n/3;v=(n+1)/3
        g.front(x,-.057,1.766,1.053,.993,'orchard',[(u,0),(v,0),(v,1),(u,1)])
    # Upper privacy screens, lightly pulled, so the surrounding landscape and
    # the structural mullions remain visible. All positions clear shell glass.
    for n,x in enumerate((-5.9,-2.10,2.1,5.9)):
        g.pose(x,4.27,0)
        h=[.505,.63,.423,.594][n]
        g.box((0,0,2.715),(2.168,.103,.082),'jade')
        g.box((0,-.019,2.68-h/2),(2.03,.022,h),'blind')
        g.box((0,-.019,2.681-h),(2.043,.042,.031),'rim')
        g.rod((.989,-.045,2.67),(.989,-.045,1.9),.005,'bone',4,caps=False)
    for x in (-7.57,7.57):
        g.pose(x,2.19,0,-math.copysign(pi/2,x))
        g.box((0,0,2.711),(2.045,.105,.081),'jade')
        g.box((0,-.017,2.454),(1.94,.024,.446),'blind')
        g.box((0,-.017,2.23),(1.956,.047,.031),'rim')
    # Flush suspended opal panels with a shadow gap and recessed diffuser.
    g.pose()
    for y in (-2.26,1.94):
        for x in [-5.92,-2.11,2.11,5.92]:
            g.box((x,y,H-.023),(1.335,.55,.046),'steel',buried=(4,5))
            g.box((x,y,H-.056),(1.363,.573,.025),'chalk',buried=(4,))
            g.quad([(x-.635,y-.238,H-.071),(x-.635,y+.238,H-.071),(x+.635,y+.238,H-.071),(x+.635,y-.238,H-.071)],'lamp')
            for k in (-1,1):
                g.box((x+k*.621,y,H-.077),(.017,.489,.013),'nickel',buried=(4,))
    # Slim acoustic ceiling grid; a single baked atlas still covers every face.
    for x in (-7.12,-4.04,-.96,.96,4.04,7.12):
        for y,d in ((-2.3,4.13),(2.15,4.4)):
            g.box((x,y,H-.01),(.022,d,.018),'cast',buried=(4,))
    for y in (-3.56,-.84,.71,3.31):
        g.box((0,y,H-.012),(15.28,.024,.016),'cast',buried=(4,))

def chair_shell(g,x,c,arm=False):
    # Continuous bent seat pan, recessed upholstery and coved back cushion.
    g.box((x,-.025,.415),(.537,.48,.046),'night',buried=(4,))
    g.board((x,-.034,.468),(.524,.475,.075),'seat',c,.063)
    for k in (-1,1):
        t=x+k*.189
        g.rod((t,.145,.39),(t,.262,.81),.017,'chrome',5,caps=False)
        if arm:
            a=x+k*.258
            g.rod((a,.137,.405),(a,.119,.651),.021,'steel',5,caps=False)
            g.box((a,-.019,.657),(.057,.331,.042),'oak')
    outline=[(-.234,.551),(.234,.551),(.266,.58),(.252,.869),(.213,.91),(-.213,.91),(-.252,.869),(-.266,.58)]
    uv=[(.5+u/.532,(v-.551)/.359) for u,v in outline]
    for i,dy in enumerate((.056,0)):
        ids=g.add([(x+u,.153+dy+(v-.551)*.264,v) for u,v in outline])
        if not i:
            g.face(ids[::-1],c,uv[::-1]);back=ids
        else:
            g.face(ids,'seat',uv)
            for i in range(8):
                j=(i+1)%8
                g.face([ids[i],back[i],back[j],ids[j]],c)
def bench(g,n,x,y,a):
    g.pose(x,y,0,a)
    g.box((0,0,.338),(n*.71-.112,.089,.095),'steel')
    g.box((0,.025,.379),(n*.71-.118,.248,.043),'nickel',buried=(5,))
    for j in range(n):
        xx=(j-(n-1)/2)*.71
        chair_shell(g,xx,'sea' if j%3 else 'navy')
    for i in (-1,1):
        xx=(n*.71/2-.28)*i
        g.box((xx,0,.18),(.08,.08,.315),'steel',buried=(4,5))
        g.box((xx,0,.051),(.096,.525,.053),'chrome')
        for j in (-1,1):
            g.box((xx,j*.206,.017),(.105,.093,.034),'rubber',buried=(4,5))
    for j in range(0,n+1):
        if n==4 and j in (1,3):continue
        xx=(j-n*.5)*.697
        g.rod((xx,0,.33),(xx,.056,.62),.022,'steel',6,caps=False)
        g.rod((xx,.056,.62),(xx,-.181,.635),.021,'chrome',6,caps=False)
        g.box((xx,-.049,.648),(.061,.331,.038),'oak')
def chair(g,x,y,a=0):
    g.pose(x,y,0,a);chair_shell(g,0,'navy',True)
    for i in (-1,1):
        for j in (-1,1):
            u=i*.216;v=j*.221
            g.rod((u,v,.017),(u*.88,v*.79,.401),.019,'steel',6,caps=False)
            g.rod((u,v,.002),(u,v,.039),.023,'rubber',6,caps='end')
def cupboard(g,x,y,z,w,d,h,n,c):
    g.box((x,y,z+.067),(w-.087,d-.075,.134),'felt',buried=(4,5))
    g.box((x,y,z+h/2+.035),(w-.027,d-.03,h-.14),'steel',buried=(4,))
    g.box((x,y,z+h-.025),(w,d,.05),'chalk','oak')
    for i in range(n):
        xx=x+(i-(n-1)/2)*(w-.034)/n
        g.box((xx,y-d/2+.002,z+h/2+.033),((w-.034)/n-.012,.043,h-.184),c,buried=(2,))
        p=xx+(-1 if i%2 else 1)*((w-.034)/n*.5-.084)
        g.box((p,y-d/2-.037,z+min(1.19,h-.192)),(.019,.039,.126),'chrome',buried=(2,))
def handbook(g,x,y,z,c):
    g.box((x,y,z+.017),(.237,.166,.034),'sand')
    g.box((x,y,z+.036),(.24,.172,.006),c,buried=(5,))
    g.box((x-.092,y,z+.041),(.02,.164,.005),'apricot',buried=(5,))
def console(g,x,y,z):
    g.board((x,y,z+.016),(.277,.221,.032),'rubber','ink',.036)
    g.box((x,y,z+.136),(.068,.051,.228),'steel')
    g.box((x,y,z+.32),(.534,.052,.318),'night')
    g.box((x,y-.039,z+.31),(.291,.038,.182),'rubber',buried=(2,))
    for i in range(5):
        g.box((x,y-.059,z+.256+i*.019),(.186,.007,.007),'ink',buried=(2,))
    g.box((x,y+.029,z+.324),(.507,.011,.279),'felt',buried=(0,))
    g.front(x,y+.036,z+.324,.496,.271,'screen',[(1,0),(0,0),(0,1),(1,1)])
    g.box((x,y+.232,z+.012),(.395,.142,.024),'ink',top='keys',buried=(5,))
    g.rod((x+.285,y+.217,z+.001),(x+.285,y+.217,z+.032),.051,'rubber',8,.036,caps='end')
def lobby(g):
    # Low accessible writing ledge and taller staff-height oak counter.
    g.pose(-4.75,-2.06,0)
    g.box((-.522,-.012,.063),(1.887,.628,.126),'night',buried=(4,5))
    g.box((-.522,-.002,.434),(1.969,.691,.699),'oak',buried=(4,))
    g.box((-.528,-.315,.57),(2.006,.119,.94),'jade')
    g.front(-.53,-.377,.559,1.984,.864,'slats')
    g.box((-.521,-.385,.133),(2.004,.025,.036),'brass')
    g.box((-.521,-.386,.965),(2.006,.024,.028),'apricot')
    plaque(g,-.522,-.378,.558,1.109,.395,'pulse','brass')
    for x in (-1.488,.432):
        g.box((x,-.112,.878),(.074,.55,.337),'oak')
    g.board((-.521,-.172,1.048),(2.061,.47,.064),'oak','rim',.077)
    g.board((.027,0,.754),(3.078,.779,.072),'salt','birch',.066)
    g.box((1.468,.005,.36),(.092,.694,.72),'oak',buried=(4,5))
    g.box((.948,.242,.452),(.975,.048,.365),'slats')
    g.box((.928,-.051,.797),(.437,.253,.014),'jade',top='agenda',buried=(5,))
    g.rod((1.04,-.071,.812),(1.193,-.022,.812),.006,'navy',6)
    g.rod((1.192,-.022,.812),(1.211,-.017,.812),.006,'brass',6,.001,caps=False)
    console(g,-.48,.07,.79)
    g.pose(-5.12,-.503,0)
    cupboard(g,0,0,0,3.354,.475,.84,6,'pale')
    for k in range(8):
        x=-1.37+k*.063;h=.249+.025*(k%3)
        g.box((x,0,.84+h/2),(.06,.231,h),['jade','birch','navy','sea'][k%4])
        g.box((x,-.118,.945),(.043,.008,.082),'sand',buried=(2,))
    g.board((1.266,0,.866),(.456,.301,.052),'bone','steel',.027)
    g.box((1.266,-.014,.995),(.426,.268,.203),'chalk')
    g.box((1.266,-.151,1.01),(.35,.018,.057),'rubber',buried=(2,))
    g.box((1.266,-.199,.97),(.339,.122,.015),'salt')
    chair(g,-5.244,-1.224)
    bloom(g,-7.18,-3.88,0,.98,111,15)
    bloom(g,-5.89,-2.195,1.08,.297,192,9)
    bench(g,5,4.885,-.698,0)
    bench(g,4,5.575,-3.859,pi)
    g.pose(3.52,-3.857,0)
    g.board((0,0,.452),(.73,.592,.056),'oak','rim',.052)
    for x in (-.28,.28):
        g.box((x,0,.214),(.061,.478,.428),'jade',buried=(4,5))
    g.box((0,0,.194),(.54,.415,.04),'oak')
    handbook(g,-.164,-.024,.48,'petrol')
    handbook(g,.092,.077,.48,'coral')
    handbook(g,.067,.077,.519,'blue')
    # A simple refill fountain. No branding and no interactive medical logic.
    g.pose(7.25,-.653,0)
    g.box((0,0,.056),(.407,.434,.112),'steel',buried=(4,5))
    g.box((0,0,.473),(.432,.422,.838),'pale')
    g.box((0,-.215,.628),(.339,.028,.323),'felt',buried=(2,))
    g.box((0,-.217,.46),(.354,.136,.044),'chrome')
    for i,c in [(-1,'sapphire'),(1,'jade')]:
        g.rod((i*.083,-.239,.782),(i*.083,-.239,.705),.027,c,7)
    g.rod((0,0,.889),(0,0,.983),.077,'navy',10,.161,caps=False)
    g.rod((0,0,.982),(0,0,1.297),.161,'azure',12,.157,caps=False)
    for z in (1.039,1.225):
        g.rod((0,0,z),(0,0,z+.027),.17,'sheen',12)
    g.rod((0,0,1.297),(0,0,1.35),.157,'azure',12,.111,caps='end')

def wheel(g,x,y):
    g.rod((x-.04,y,.069),(x+.04,y,.069),.07,'rubber',9)
    g.rod((x-.046,y,.069),(x+.046,y,.069),.039,'steel',8)
    g.box((x,y,.15),(.064,.068,.119),'nickel',buried=(4,))
    g.rod((x,y,.183),(x,y,.231),.042,'coal',6,caps=False)

def privacy(g,x,y,scale=1,flip=1,n=0):
    # A lower washable drape and a visually lighter perforated top strip are
    # one continuous cloth surface. Two profile changes break up the silhouette.
    g.pose(x,y,0)
    g.box((0,-.47,3.007),(.042,2.377,.093),'chrome',buried=(4,))
    g.box((0,-.47,2.955),(.021,2.365,.024),'steel')
    w=1.226*scale
    for j in range(8):
        t=j/7
        g.rod((0,w*(t-.5),2.957),(.02,w*(t-.5),2.686),.008,'nickel',4,caps=False)
    prev=[]
    for i in range(49):
        t=i/48
        pts=[]
        for k,(v,offset) in enumerate(((0,.311),(.092,.526),(.62,1.807),(.829,2.308),(1,2.722))):
            wave=2*pi*(7*t+.033*sin(8*v+3*t+n))
            dx=(.061-.013*v)*sin(wave)+.009*sin(3*t+8*v+n)
            yy=flip*(t-.5)*w+.018*sin(3*v+9*t+n)
            zz=offset+.012*sin(wave+.9)+(.017*sin(t*18+n) if k==0 else 0)
            pts.append((dx,yy,zz))
        cur=g.add(pts)
        if i:
            vs=(0,.092,.62,.829,1)
            for j in range(4):
                g.face([prev[j],cur[j],cur[j+1],prev[j+1]],'curtain',
                    [(t-1/48,vs[j]),(t,vs[j]),(t,vs[j+1]),(t-1/48,vs[j+1])],True)
        prev=cur

def cot(g,x,i):
    g.pose(x,2.965,0)
    for a in (-.391,.391):
        for b in (-.855,.855):
            wheel(g,a,b)
        g.box((a,0,.246),(.069,1.833,.085),'cast')
        g.rod((a,-.74,.264),(a,.581,.47),.031,'nickel',6,caps=False)
        g.rod((a,.74,.264),(a,-.581,.47),.031,'chrome',6,caps=False)
    for b in (-.832,.832):
        g.box((0,b,.223),(.795,.058,.066),'steel')
    g.board((0,0,.461),(1.034,2.06,.079),'chalk','cast',.062)
    soft(g,0,0,.489,.979,2.02,.151,'linen','salt',.013,0,8+i)
    # Fitted blanket, hem folds, pillow and stitched contrasting fold-back.
    soft(g,0,-.292,.622,.997,1.442,.073,'quilt','sea',.019,0,i+1)
    soft(g,0,.409+.014*i,.65,.985,.213,.053,'linen','fold',.012,.058,i)
    soft(g,.041*sin(i+2),.747,.671,.749,.448,.125,'linen','salt',.042,.177,i+4)
    # Foot and head boards have an open grab handle and a contrasting bumper.
    for sign,h in [(-1,.91),(1,1.02)]:
        y=sign*1.042
        for a in (-.465,.465):
            g.rod((a,y,.355),(a,y,h-.048),.029,'chrome',7)
            g.rod((a,y,h-.045),(a*.88,y,h-.017),.022,'chrome',6,caps=False)
            g.rod((a,y,.44),(a,y,.509),.061,'felt',8)
        g.rod((-.412,y,h-.018),(.412,y,h-.018),.021,'salt',7)
        g.box((0,y,(h+.382)/2),(.902,.073,h-.573),'bone')
        g.box((0,y-.04*sign,(h+.382)/2),(.849,.013,h-.60),'pale')
        g.box((0,y+.043*sign,(h+.382)/2),(.862,.018,h-.606),'mint')
        g.box((0,y+.056*sign,(h+.416)/2),(.334,.012,.035),'sea')
        if sign<0:
            # Three raised point patterns distinguish the beds without records.
            for j in range(i+1):
                xx=.318+j*.034
                g.rod((xx,y-.047,.594),(xx,y-.06,.594),.012,'navy',7,caps='end')
    for sign in (-1,1):
        xx=sign*.506
        for yy in (.01,.786):
            g.rod((xx,yy,.468),(xx,yy,.857),.018,'chrome',6,caps=False)
            g.rod((xx,yy,.803),(xx,yy,.858),.022,'jade',6)
        for q in (.63,.773,.857):
            g.rod((xx,.008,q),(xx,.788,q),.019 if q<.82 else .028,'pale' if q<.82 else 'sea',6)
        g.box((xx,.055,.464),(.047,.097,.107),'steel')
    # Bedside cupboard with reveal, recessed toe and a pale oak top.
    g.pose(x+.84,3.735,0)
    g.box((0,0,.07),(.339,.41,.14),'steel',buried=(4,5))
    g.box((0,0,.433),(.403,.455,.61),'felt')
    g.box((0,-.236,.356),(.394,.027,.429),'pale',buried=(2,))
    g.box((0,-.236,.652),(.394,.027,.143),'chalk',buried=(2,))
    g.box((0,-.255,.654),(.141,.028,.024),'nickel',buried=(2,))
    g.box((-.131,-.255,.474),(.024,.028,.124),'nickel',buried=(2,))
    g.board((0,0,.75),(.439,.502,.04),'oak','birch',.019)
    if i==0:handbook(g,-.041,.026,.77,'navy')
    elif i==1:
        g.rod((-.07,.04,.77),(-.07,.04,.905),.054,'sheen',10,.066)
        g.rod((-.07,.04,.904),(-.07,.04,.908),.058,'blue',10,caps='end')
    else:bloom(g,x+.79,3.781,.77,.348,129,10)
    # Wall luminaires only at masonry piers, not floating in window panes.
    g.pose([.552,3.855,7.236][i],4.371,0)
    g.box((0,-.039,1.708),(.559,.084,.19),'jade',buried=(2,))
    g.box((0,-.085,1.708),(.513,.028,.131),'chalk',buried=(2,))
    g.box((0,-.101,1.687),(.475,.022,.083),'lamp',buried=(2,))
    g.box((0,-.031,1.49),(.329,.066,.106),'cast',buried=(2,))
    g.box((-.098,-.068,1.49),(.067,.021,.077),'apricot',buried=(2,))
    for dx in (0,.091):
        g.rod((dx,-.063,1.49),(dx,-.079,1.49),.028,'felt',8,caps='end')

def ward(g):
    for i,x in enumerate((1.45,3.85,6.25)):
        cot(g,x,i)
    privacy(g,2.65,3.615,n=0)
    privacy(g,5.05,3.615,.843,-1,2)
    g.pose(.07,2.31,0,pi/2)
    plaque(g,0,0,1.88,1.838,.746,'orchard')
    g.pose(5.081,-.075,0,pi)
    plaque(g,0,0,1.782,1.399,.546,'pulse','birch')

def examination(g):
    # A padded inspection couch on a quiet X frame with a narrow head rest.
    g.pose(-5.92,3.51,0)
    for y in (-.313,.313):
        g.box((0,y,.088),(1.82,.063,.069),'steel')
        for s in (-1,1):
            g.rod((s*.809,y,.077),(-s*.51,y,.613),.035,'chrome' if s>0 else 'cast',6,caps=False)
            g.rod((s*.792,y,.003),(s*.792,y,.072),.049,'rubber',7,caps='end')
        g.rod((0,y-.045,.378),(0,y+.045,.378),.061,'steel',9)
    g.board((0,0,.602),(2.093,.803,.076),'chalk','steel',.089)
    soft(g,.291,0,.632,1.498,.829,.123,'seat','sea',.018,0,147)
    soft(g,-.752,0,.633,.567,.829,.148,'seat','sea',.026,0,79)
    soft(g,-.798,0,.77,.329,.579,.052,'linen','bone',.029,0,28)
    for y in (-.34,.34):
        g.rod((-.86,y,.565),(-.86,y,.412),.018,'nickel',6,caps=False)
    g.rod((-.86,-.355,.428),(-.86,.355,.428),.079,'salt',12)
    # Hand basin and storage on the west wall. Recessed inset ceramic bowl.
    g.pose(-7.319,1.06,0,pi/2)
    cupboard(g,0,0,0,1.448,.567,.85,3,'pale')
    g.board((-.215,-.004,.865),(.669,.418,.03),'chalk','bone',.071)
    g.board((-.215,-.024,.882),(.57,.32,.015),'cast','chalk',.069)
    g.board((-.215,-.024,.891),(.49,.246,.009),'pale','bone',.054)
    g.rod((-.223,-.01,.895),(-.223,-.01,.901),.038,'steel',10,caps='end')
    g.rod((-.223,.213,.85),(-.223,.213,1.11),.022,'chrome',7)
    g.rod((-.223,.213,1.089),(-.223,.01,1.089),.022,'nickel',7)
    g.rod((-.223,.013,1.103),(-.223,.013,1.053),.021,'chrome',7)
    g.box((-.223,.168,.959),(.044,.116,.019),'steel')
    g.box((.421,.021,.918),(.225,.138,.136),'chalk')
    g.box((.421,.021,.989),(.131,.05,.009),'steel',buried=(5,))
    # Task light, folded hand towels and a ceramic pump at the sink.
    g.rod((.168,.139,.851),(.168,.139,1.011),.043,'mint',8,.046,caps='end')
    g.rod((.168,.139,1.006),(.168,.139,1.047),.018,'steel',6,caps=False)
    g.box((.168,.11,1.051),(.029,.091,.012),'chrome')
    g.pose(-7.68,.668,0,pi/2)
    g.box((0,-.015,1.478),(.801,.03,.604),'jade',buried=(2,))
    g.box((0,-.038,1.49),(.742,.023,.554),'sheen',buried=(2,))
    g.box((0,-.087,1.827),(.803,.174,.054),'steel',buried=(2,))
    g.box((0,-.113,1.791),(.728,.099,.027),'lamp',buried=(4,))
    g.box((0,-.102,1.176),(.849,.203,.044),'salt',buried=(2,))
    for i in range(3):
        g.board((.197-.009*i,-.112,1.222+.047*i),(.31,.157,.047),'linen','fold' if i==1 else 'chalk',.036)
    # The tall locker fits in the pier between the divider and rear window.
    g.pose(-.568,3.92,0)
    cupboard(g,0,0,0,.795,.743,2.17,2,'mint')
    for i in (-1,1):
        for j in range(3):
            g.box((i*.189,-.396,1.868+j*.052),(.219,.013,.014),'felt',buried=(2,))
    g.pose(-3.4,2.476,0)
    g.board((0,0,.746),(1.47,.736,.068),'oak','rim',.053)
    g.box((0,-.19,.49),(1.297,.041,.379),'pale')
    g.box((.626,0,.356),(.077,.633,.712),'jade',buried=(4,5))
    cupboard(g,-.438,.001,0,.468,.646,.712,1,'pale')
    console(g,-.312,-.064,.78)
    g.box((.305,-.067,.788),(.415,.245,.016),'jade',top='agenda',buried=(5,))
    g.rod((.121,-.053,.802),(.27,-.104,.802),.006,'navy',6)
    handbook(g,.422,.206,.78,'petrol')
    # Pivoting enamel task lamp with a lead-colored shade and broad diffuser.
    u=.572;v=-.192
    g.rod((u,v,.78),(u,v,.81),.103,'jade',12,.091,caps='end')
    g.rod((u,v,.808),(u+.042,v,1.189),.014,'nickel',7,caps=False)
    g.rod((u+.042,v,1.188),(u-.141,v+.049,1.284),.013,'chrome',7,caps=False)
    g.rod((u+.042,v-.025,1.189),(u+.042,v+.025,1.189),.026,'jade',8)
    g.rod((u-.138,v+.051,1.298),(u-.173,v+.096,1.196),.043,'jade',12,.112,caps='start')
    g.rod((u-.173,v+.096,1.196),(u-.177,v+.101,1.187),.113,'mint',12,.115,caps='start')
    g.rod((u-.177,v+.101,1.187),(u-.178,v+.103,1.184),.103,'glow',12,caps='end')
    chair(g,-3.41,3.239)
    chair(g,-3.41,1.488,pi)
    # Quiet end-wall mural and a daylight clock; no medical instructions.
    g.pose(-.07,1.68,0,-pi/2)
    plaque(g,0,0,1.78,1.732,.674,'orchard')
    g.pose(-3.967,4.38,0)
    g.rod((0,-.004,1.833),(0,-.062,1.833),.226,'jade',24,caps='start')
    g.round_sign(0,-.064,1.833,.212,'clock',24)
    # A shallow wall cabinet and linen trays keep the examination room distinct
    # from a generic office. Recessed so the circulation aisle stays clear.
    g.pose(-5.616,-.075,0,pi)
    g.box((0,-.017,1.776),(2.106,.033,1.118),'felt',buried=(2,))
    for k in (-1,1):
        g.box((k*1.035,-.103,1.77),(.043,.2,1.144),'oak')
        g.box((k*.511,-.095,1.39),(1.012,.135,.345),'pale',buried=(2,))
        g.box((k*.511,-.169,1.39),(.958,.027,.294),'chalk',buried=(2,))
        g.box((k*.511,-.192,1.409),(.218,.038,.026),'steel',buried=(2,))
    for h in [1.206,1.584,1.95,2.33]:
        g.box((0,-.105,h),(2.045,.202,.038),'birch',top='oak')
    for i,(x,n) in enumerate([(-.746,3),(-.362,4),(.162,2),(.612,4)]):
        for j in range(n):
            g.board((x+.005*j,-.122,1.632+j*.059),(.324,.163,.058),'linen','mint' if (i+j)%3==0 else 'bone',.038)
    for i in range(3):
        x=(i-1)*.578
        g.box((x,-.117,2.093),(.512,.161,.248),'chalk' if i==1 else 'mint')
        g.box((x,-.202,2.106),(.131,.022,.038),'steel',buried=(2,))
        g.box((x,-.12,2.222),(.524,.179,.034),'salt')
    g.pose(-3.724,-.075,0,pi)
    plaque(g,0,0,1.775,.993,.414,'pulse','birch')

def build():
    import details
    details.register()
    g=Batch()
    envelope(g);lobby(g);ward(g);examination(g)
    details.build(g)
    ob=g.put('Chashmasor waiting hall, exam and three beds',surface())
    ob['scope']='Original static hospital fit-out. No interaction or records.'
    ob['ward_beds']=3;ob['waiting_seats']=9
    bpy.context.view_layer.update()
    return ob
