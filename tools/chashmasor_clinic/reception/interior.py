"""OROM | Public reception, daytime. Original procedural geometry and atlas.
Blender 4.3 + Pillow, NumPy, DejaVu Sans (raster lettering only). No downloaded art.
Origins in metres +Z up with the door at the south. Local Z above finished floor.
This is an independently staged fit-out, not a world or gameplay registration.
"""
import math, tempfile, random
from math import pi, cos, sin, sqrt
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
import bpy
from mathutils import Vector

FLOOR=.24
X,Y,H=4.05,2.83,2.81
S=1280
ATLAS={
 'floor': (0,0,896,624), 'info': (896,0,1280,336), 'art': (896,336,1280,624),
 'sign': (0,624,800,864), 'kilim': (800,624,1280,864),
 'walnut':(0,864,480,1008), 'oak':(480,864,960,1008), 'shade':(960,864,1280,1008),
 'lining':(0,1008,480,1168),'clock':(480,1008,656,1184),'leaf':(656,1008,752,1184),
 'form':(752,1008,880,1184),'pot':(880,1008,1040,1184),'fold':(1040,1008,1168,1184),
 'stripe':(0,1168,112,1280), 'marquetry':(112,1168,336,1280),
 'blotter':(336,1168,480,1280), 'service':(1168,1008,1280,1184)
}
COLORS={
 'navy':'#233d52','blue':'#3f6072','grip':'#142939','blueblack':'#192f3c',
 'teal':'#2c5e63','gold':'#ba8945','shine':'#e7b971','brass':'#815326',
 'birch':'#c38f59','rim':'#90542f','worn':'#6c3920','dark':'#49271b',
 'soil':'#362a20','black':'#252826','green':'#3f5733','lime':'#95a85f',
 'chrome':'#acaca2','ivory':'#e9e4d1','bone':'#c9c5b5','white':'#f7efdc',
 'sage':'#9cafa9','plaster':'#d8cfbd','paper':'#ddd2b8','chalk':'#ebe5d2',
 'rose':'#8b4135','brick':'#a55237','clay':'#b16b4e','wine':'#672e32',
 'pale':'#658891','ochre':'#e59c38','seat':'#395458','seat2':'#557376',
 'pea':'#9a966d','ink':'#32383d','oakline':'#a77b50','lamp':'#275752',
 'spruce':'#25433a','leather':'#9f6842','potrim':'#c58765','bianco':'#f6ede3',
 'sky':'#557e92','amber':'#b06f34','border':'#606c70','stone':'#797975',
 'ochre2':'#c59e54','mint':'#a2b399','moss':'#63683d','plate':'#b29f86',
}
for i,k in enumerate(COLORS):
    u=480+(i%25)*32;v=1184+(i//25)*32
    ATLAS[k]=(u,v,u+32,v+32)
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
    """Two sizes of terrazzo chips, hand cut tile border and texture-space contacts."""
    w,h=1344,936; im=Image.new('RGB',(w,h)); d=ImageDraw.Draw(im,'RGBA')
    rng=random.Random(72143)
    Xn,Yn=14,10
    for j in range(Yn):
        for i in range(Xn):
            x0=round(4+i*(w-8)/Xn);x1=round(4+(i+1)*(w-8)/Xn)
            y0=round(4+j*(h-8)/Yn);y1=round(4+(j+1)*(h-8)/Yn)
            border=min(i,j,Xn-1-i,Yn-1-j)==0
            a=rng.randint(-6,5)
            col=(154+a,155+a,145+a) if border else (196+a,188+a,171+a)
            d.rectangle((x0-5,y0-5,x1+4,y1+4),fill=col)
    for j in range(Yn+1):
        y=round(4+j*(h-8)/Yn)
        d.line((0,y,w,y),(55,48,37,144),2)
        d.line((0,y+2,w,y+2),(255,250,228,97),1)
    for i in range(Xn+1):
        x=round(4+i*(w-8)/Xn)
        d.line((x,0,x,h),(62,49,36,134),2);d.line((x+2,0,x+2,h),(255,247,222,109),1)
    for j in range(1,Yn):
        for i in range(1,Xn):
            if i not in (1,Xn-1) and j not in (1,Yn-1): continue
            x=4+i*(w-8)/Xn;y=4+j*(h-8)/Yn
            d.polygon([(x+15,y),(x,y+15),(x-15,y),(x,y-15)],fill='#77776e')
            d.polygon([(x+11,y),(x,y+11),(x-11,y),(x,y-11)],fill='#435962')
    for i in range(32500):
        x=rng.randint(0,w); y=rng.randint(0,h); u=rng.uniform(.45,2.3); a=rng.uniform(.4,1.4)
        c=rng.choice(((106,94,72,83),(250,249,227,128),(60,71,76,75),(241,230,212,120)))
        d.polygon([(x+u,y),(x+.3*u,y+a*u),(x-u,y+.3*u),(x-.3*u,y-.75*u)],fill=c)
    for i in range(142):
        x=rng.randrange(w); y=rng.randrange(h)
        d.arc((x-48,y-29,x+47,y+31),rng.randrange(160,213),rng.randrange(215,234),(83,61,32,31),1)
    a=np.asarray(patina(im,np.random.default_rng(16),2.5,2,4),dtype='f4').copy()
    def px(x,y):return ((.5+x/(2*X))*(w-8)+4,(.5-y/(2*Y))*(h-8)+4)
    def contact(boxes,blur):
        mask=Image.new('L',(w,h)); p=ImageDraw.Draw(mask)
        for x1,y1,x2,y2,val in boxes:
            p.rounded_rectangle([px(x1,y2),px(x2,y1)],radius=12,fill=val)
        a[:]*=(1-np.asarray(mask.filter(ImageFilter.GaussianBlur(blur)),dtype='f4')[:,:,None]/255)
    footprints=[(-1.93,.61,.83,1.38,87),(.84,.66,2.05,1.41,39),
        (3.29,-1.84,3.99,.74,63),(-3.66,2.27,-2.16,2.86,113),
        (-3.75,.12,-3.25,.55,87),(2.87,1.92,3.45,2.50,92),
        (-1.87,-1.08,.74,.50,55),(-1.02,1.5,-.37,2.01,38)]
    contact(footprints,26)
    contact([(-1.82,.69,.78,1.34,88),(-3.59,2.38,-2.21,2.85,77),(-1.81,-1.07,.71,.498,46),
        (1.95,.66,2.09,1.31,84),(-3.61,.22,-3.35,.46,113),(3.03,2.05,3.32,2.36,141)]+
        [(x-.049,y-.064,x+.049,y+.064,156) for x in (3.42,3.88) for y in (-1.73,-.57,.586)],6)
    yy,xx=np.mgrid[:h,:w].astype('f4')
    dist=np.minimum(np.minimum(xx,w-1-xx),np.minimum(yy,h-1-yy))
    a*=1-.34*np.exp(-dist[:,:,None]/31.)
    return Image.fromarray(a.clip(0,255).astype('u1'))

def mountains():
    """Original small gouache of a highland lake. Layered mountain silhouettes."""
    im=Image.new('RGB',(768,576),'#7badaa');d=ImageDraw.Draw(im,'RGBA');r=random.Random(325)
    for j in range(350):
        t=j/350;d.line((0,j,768,j),(round(108+t*144),round(154+t*57),round(177+t*2)))
    d.ellipse((482,83,557,158),fill='#f5deb2')
    for _ in range(15):
        x=r.randrange(768);y=r.randrange(75,200)
        d.ellipse((x,y,x+r.randrange(70,250),y+r.randrange(2,7)),fill=(254,239,209,86))
    def ridge(vertices,col,rough=4):
        points=[]
        for (x,y),(u,v) in zip(vertices,vertices[1:]):
            for xx in range(x,u,3):
                points.append((xx,y+(v-y)*(xx-x)/(u-x)+r.gauss(0,rough)))
        d.polygon([(0,571)]+points+[(771,571)],fill=col)
    ridge([(0,143),(100,198),(160,117),(209,189),(337,101),(444,225),
           (590,159),(650,216),(775,126)],'#8897a7')
    for x,y,w,h in ((160,117,60,58),(337,99,103,99),(592,159,55,36)):
        d.polygon([(x-w,y+h),(x,y),(x+w*.77,y+h),(x+14,y+h*.55),(x-16,y+h*.83),
                   (x-7,y+h*.38)],fill='#efeada')
        d.polygon([(x,y+1),(x+w*.78,y+h),(x+17,y+h*.68),(x+27,y+h*.9)],
                   fill='#b4c3cc')
    ridge([(0,191),(118,228),(228,181),(335,286),(451,218),(512,250),(640,193),(775,243)],'#546b77',2)
    ridge([(0,245),(180,282),(248,247),(408,324),(544,289),(675,231),(775,223)],'#465f58',2)
    d.rectangle((0,317,769,576),fill='#5b929b')
    for _ in range(500):
        x=r.randrange(768);y=r.randrange(317,576)
        d.line((x,y,x+r.randrange(3,94),y),fill=r.choice(((246,213,174,75),(139,193,171,100),(57,71,75,86))),width=r.randrange(1,4))
    ridge([(0,319),(172,398),(311,436),(465,480),(541,418),(773,319)],'#ba9762',3)
    for i in range(47):
        x=r.choice([r.randint(-12,201),r.randint(589,789)]);y=368+min(x,768-x)*.44+r.uniform(-41,115)
        h=r.uniform(25,115);w=h*.13
        d.line((x,y-h,x,y),fill='#4a3a2a',width=3)
        for j in range(4):
            z=y-h+j*h*.18;c=r.choice(['#2e5254','#3e5948','#38514d'])
            d.polygon([(x,z),(x-w*(.4+j*.22),z+.33*h),(x+w*(.5+j*.25),z+.36*h)],fill=c)
    ridge([(0,460),(240,486),(388,528),(515,504),(628,465),(778,441)],'#7b7e42',4)
    for i in range(1200):
        x=r.randrange(768);y=r.randrange(452,576)
        d.line((x,y,x+r.randrange(1,8),y-r.randrange(0,12)),fill=r.choice(['#868347','#ccd094','#977141','#dfb458']),width=2)
    return patina(im,np.random.default_rng(232),14,4,2)

def medallion(d,x,y,r,colors):
    for k,col in enumerate(colors):
        q=r*(1-k*.21)
        d.polygon([(x+cos(i*pi/8)*q*(.68 if i%2 else 1),y+sin(i*pi/8)*q*(.68 if i%2 else 1)) for i in range(16)],fill=col)
    d.ellipse((x-r*.12,y-r*.12,x+r*.12,y+r*.12),fill=colors[0])

def rug():
    a=Image.new('RGB',(960,480),'#812e2b');d=ImageDraw.Draw(a,'RGBA');r=random.Random(124)
    ivory='#d7b882'; dark='#1e3d49'; blue='#3e7376'; red='#973831'; ochre='#b47640'
    for u,w,c in [(6,7,dark),(15,3,ivory),(20,4,ochre),(28,30,dark),(61,3,ivory),(66,4,blue),(75,3,ochre)]:
        d.rectangle((u,u,959-u,479-u),outline=c,width=w)
    for x in range(42,936,36):
        for y in (42,437): medallion(d,x,y,16,[ivory,blue,red])
    for y in range(78,427,36):
        for x in (42,917): medallion(d,x,y,16,[ivory,blue,red])
    for x in (218,480,742):
        for y in (240,):
            for k,c in enumerate((dark,ivory,ochre,dark,blue)):
                v=134-8*k
                d.polygon([(x-v,y),(x-v*.72,y-v*.71),(x,y-v),(x+v*.72,y-v*.71),(x+v,y),
                         (x+v*.72,y+v*.71),(x,y+v),(x-v*.72,y+v*.71)],fill=c)
            medallion(d,x,y,100,[ivory,dark,red,ochre])
            for xx in (-1,1):
                for yy in (-1,1):
                    medallion(d,x+xx*53,y+yy*54,20,[dark,ochre,ivory])
    for x in (115,349,611,845):
        for y in (111,368):medallion(d,x,y,31,[ivory,dark,blue])
    for j in range(0,480,3): d.line((0,j,960,j),(34,8,0,r.randrange(17,76)))
    for i in range(0,960,4):d.line((i,0,i,480),(255,220,176,r.randrange(1,22)))
    return patina(a,np.random.default_rng(25),12,7,3)

def welcome():
    a=Image.new('RGB',(1600,480),'#213e55');d=ImageDraw.Draw(a,'RGBA')
    for i in range(30):
        col=(112,163,174,26);x=i*64
        d.line((x-220,460,x,240,x-220,20),col,width=3)
    for u,w,c in [(15,5,'#b69863'),(31,2,'#cea659')]:
        d.rounded_rectangle((u,u,1599-u,479-u),radius=13,outline=c,width=w)
    # A sun between three original mountain ridges, not an official insignia.
    d.ellipse((116,101,382,367),outline='#dcc18c',width=6)
    d.ellipse((227,155,292,220),fill='#d59a52')
    d.line([(135,289),(215,190),(250,240),(294,206),(366,290)],'#f2ebd1',width=14,joint='curve')
    d.line([(185,285),(222,242),(242,269),(269,247),(310,286)],'#daba79',width=7)
    d.line((189,307,307,307),'#e3bd71',width=5)
    d.line((455,94,455,386),'#c9a86c',width=3)
    label(d,991,175,'ХУШ ОМАДЕД',129,'#f5e6c7',True,maxw=996)
    label(d,991,321,'Қабули шаҳрвандон',73,'#e1c38b',maxw=968)
    return patina(a,np.random.default_rng(57),1.7,3,2)
def texture():
    rng=random.Random(6013); gen=np.random.default_rng(31762)
    atlas=Image.new('RGB',(S,S),(128,117,89))
    def put(slot,im):
        x,y,u,v=ATLAS[slot]
        if im.size!=(u-x,v-y):
            im=im.resize((u-x,v-y),Image.Resampling.LANCZOS)
            if slot in ('art','clock','form','info','sign','kilim'): im=im.filter(ImageFilter.UnsharpMask(1,52,3))
        atlas.paste(im,(x,y))
    put('floor',flooring());put('art',mountains());put('sign',welcome());put('kilim',rug());put('clock',clockdial())
    for slot,color,i in [('oak',(181,130,82),76),('walnut',(135,84,49),83)]:
        im=timber(752,236,color,i); d=ImageDraw.Draw(im,'RGBA')
        for j in range(107):
            x=rng.randrange(752); y=rng.randrange(236); tail=rng.randrange(6,39)
            d.line((x,y,x+tail,y+rng.randrange(-2,3)),(247,201,158,rng.randrange(18,89)))
        for j in range(8):
            u,v=rng.randint(60,692),rng.choice([rng.randint(5,36),rng.randint(201,228)])
            d.arc((u-44,v-33,u+44,v+33),124,297,(85,41,20,43),2)
        put(slot,im)
    # Fluted sawn-oak side and end grain; narrow boards separated by dark reveals.
    pan=timber(146,504,(142,87,54),3660).transpose(Image.Transpose.ROTATE_90)
    d=ImageDraw.Draw(pan,'RGBA')
    for i in range(20):
        x=6+i*25.8
        d.rectangle((x,0,x+4,146),(19,10,5,127)); d.line((x+5,0,x+5,146),(249,201,144,127),2)
        d.rectangle((x+6,0,x+25,147),(255,224,184,rng.randint(0,23)))
    # Darkened returns beneath the top, between the rails and against the posts.
    for k in range(27):
        alpha=round(127*math.exp(-k/9))
        d.rectangle((k,k,503-k,145-k),outline=(27,11,6,alpha))
    put('stripe',pan)
    # One dedicated oak face cut from the existing stripe slot. Routed shadow
    # follows the raised ceramic medallion and the edge of its timber frame.
    w,h=672,336; pan=timber(w,h,(136,84,49),83)
    y,x=np.mgrid[:h,:w].astype('f4')
    rx=(x-w*.5)/(w-24)*1.282; ry=(y-h*.5)/(h-24)*.701
    edge=np.minimum(.641-abs(rx),.3505-abs(ry))
    dist=np.maximum(0.,np.hypot(rx,ry)-.236)
    shade=1-.49*np.exp(-dist/.021)-.37*np.exp(-np.maximum(edge,0)/.024)
    pan=Image.fromarray((np.array(pan)*shade[:,:,None]).clip(0,255).astype('u1'))
    d=ImageDraw.Draw(pan,'RGBA')
    for k,c,b in ((28,'#582b16',5),(31,'#be8546',3),(42,'#653618',3)):
        d.rounded_rectangle((k,k,w-k,h-k),radius=7,outline=c,width=b)
    for i in (-1,1):
        for j in (-1,1):
            def pt(u,v):return (w*.5+i*(w*.5-u),h*.5+j*(h*.5-v))
            d.line([pt(147,32),pt(111,32),pt(69,74),pt(32,111),pt(32,125)],'#dfac64',4)
            for t,col in ((24,'#572f20'),(19,'#d49f5c'),(11,'#753c1e')):
                d.polygon([pt(70-t,74),pt(70,74-t),pt(70+t,74),pt(70,74+t)],col)
    put('marquetry',pan)
    # Green writing leather: rolled edge, waxed seam and folded brass corners.
    a=Image.new('RGB',(432,336),'#25433a');d=ImageDraw.Draw(a,'RGBA')
    for k,c,b in ((16,'#172b25',8),(22,'#648370',3),(32,'#192e2a',4)):
        d.rounded_rectangle((k,k,431-k,335-k),radius=11,outline=c,width=b)
    for i in range(45,391,11):
        for j in (32,303):d.line((i,j,i+5,j),'#bdab77',2)
    for i in range(45,291,11):
        for j in (32,399):d.line((j,i,j,i+5),'#bdab77',2)
    for i in (0,431):
        for j in (0,335):
            d.polygon([(i,j),(i+(47 if i==0 else -47),j),(i,j+(47 if j==0 else -47))],'#bf9459')
    put('blotter',patina(a,np.random.default_rng(314),3,4,4))
    a=Image.new('RGB',(480,160),'#899b9a');d=ImageDraw.Draw(a,'RGBA')
    for i in range(18):
        x=4+i*472/17
        d.line((x,0,x,160),(51,75,78,171),2);d.line((x+2,0,x+2,160),(206,214,190,150),1)
        d.rectangle((x+3,0,x+26,160),(22,44,63,rng.randint(0,27)))
    for j in range(39):
        d.line((0,2+j,480,2+j),(26,31,28,round(106*math.exp(-j/10))))
        d.line((0,158-j,480,158-j),(51,44,36,round(137*math.exp(-j/13))))
    for i in range(109):
        x=rng.randrange(480);y=rng.randrange(160)
        d.line((x,y,x+rng.randrange(-1,2),y+rng.randrange(2,16)),(240,223,199,rng.randrange(21,70)))
    put('lining',patina(a,gen,5,3,3))
    a=Image.new('RGB',(320,144),'#d9c8a7');d=ImageDraw.Draw(a,'RGBA')
    for j in range(2,145,9):
        d.line((0,j,319,j),(123,106,78,117),2);d.line((0,j+2,319,j+2),(248,239,222,194),1)
    for x in (39,281):d.line((x,0,x,144),(250,248,242,183),3)
    put('shade',patina(a,gen,5,1,3))
    a=Image.new('RGB',(240,176),'#436568');d=ImageDraw.Draw(a,'RGBA')
    for k in range(13):
        d.rounded_rectangle((k,k,239-k,175-k),radius=max(1,16-k),outline=(16,36,33,round(166*math.exp(-k/7))))
    d.rounded_rectangle((15,15,224,160),radius=9,outline=(229,203,160,67),width=2)
    for i in range(90):
        x=rng.randrange(240);y=rng.randrange(176)
        d.line((x,y,x+rng.randrange(2,8),y+rng.randrange(-2,4)),(202,174,141,rng.randrange(14,57)))
    put('fold',patina(a,gen,5,3,3))
    a=Image.new('RGB',(160,176),'#ab583b');d=ImageDraw.Draw(a,'RGBA')
    for j in (8,12,123,141,160):d.line((0,j,160,j),(244,161,105,215),3)
    for x in range(10,172,28):medallion(d,x,93,12,['#f4c789','#864131'])
    put('pot',patina(a,gen,6,4,3))
    a=Image.new('RGB',(96,176),'#52713d');d=ImageDraw.Draw(a,'RGBA')
    d.polygon([(48,0),(48,176),(96,176),(96,0)],fill='#79914e')
    for i in range(23):
        y=i*7;d.line((1,y,48,y+25,95,y),(190,205,106,98),1)
    d.line((48,0,48,176),'#a3b968',2);put('leaf',patina(a,gen,5,6,5))
    a=Image.new('RGB',(256,352),'#f2e9d8');d=ImageDraw.Draw(a)
    label(d,128,51,'Ариза',23,'#284956',True)
    for i in range(11):
        y=89+i*19
        d.line((31,y,225,y),'#87989d',1)
    d.line((26,316,84,316),'#718691',2);d.line((136,316,218,316),'#718691',2)
    put('form',a)
    a=Image.new('RGB',(768,672),'#d7cfb8');d=ImageDraw.Draw(a,'RGBA')
    d.rectangle((12,12,754,660),outline='#4f4233',width=8)
    d.rectangle((22,23,745,142),fill='#254b56')
    label(d,384,69,'ТАРТИБИ ҚАБУЛ',60,'#eaf1df',True,maxw=690)
    label(d,384,119,'Қабулгоҳи шаҳрвандон',32,'#e0dcbb',maxw=655)
    for i,(title,body,col) in enumerate((
        ('Варақаро гиред','Варақаҳо назди пештахта','#16696c'),
        ('Аризаро пур кунед','Намуна дар тарафи рост','#886322'),
        ('Навбати худро интизор шавед','Рақам дар лавҳаи пештахта','#3b6377'))):
        y=173+i*114
        d.rounded_rectangle((38,y,730,y+100),radius=12,fill='#eee8d6',outline='#b5a788',width=3)
        d.ellipse((56,y+15,130,y+89),fill=col)
        label(d,93,y+53,str(i+1),43,'#f6f1df',True)
        label(d,154,y+36,title,37,'#29444a',True,anchor='lm',maxw=550)
        label(d,154,y+74,body,28,'#484e4a',anchor='lm',maxw=550)
    d.rectangle((38,540,730,624),fill='#c3d3c7')
    label(d,384,580,'Душанбе–Ҷумъа   08:00–17:00',38,'#254b56',True,maxw=665)
    put('info',patina(a,gen,2,1.5,1))
    a=Image.new('RGB',(224,352),'#20373b');d=ImageDraw.Draw(a)
    d.rounded_rectangle((12,12,212,340),radius=17,outline='#5f8385',width=7)
    label(d,112,48,'НАВБАТ',36,'#dae5cc',True,maxw=182)
    label(d,112,153,'03',112,'#f5b453',True)
    d.line((25,225,200,225),fill='#79a3a3',width=3)
    label(d,112,264,'ҚАБУЛ',37,'#d0e5da',True)
    label(d,112,301,'01',35,'#a3c9b7',True)
    put('service',a)
    for k,c in COLORS.items():
        put(k,patina(Image.new('RGB',(32,32),c),gen,1.2,1.6,1.8))
    return atlas

def surface():
    img=texture()
    with tempfile.TemporaryDirectory(prefix='orom_visit_') as folder:
        path=Path(folder)/'OROM_Reception.jpg'
        img.save(str(path),quality=83,optimize=True,subsampling=2)
        tex=bpy.data.images.load(str(path),check_existing=False)
        tex.pack();tex.filepath_raw='//OROM_Reception.jpg'
    m=bpy.data.materials.new('OROM | Public hall • oiled walnut, lining and stone')
    m.use_nodes=True;m.use_backface_culling=False
    nt=m.node_tree;bs=nt.nodes.get('Principled BSDF')
    node=nt.nodes.new('ShaderNodeTexImage');node.image=tex;node.location=(-420,260)
    nt.links.new(node.outputs['Color'],bs.inputs['Base Color'])
    bs.inputs['Roughness'].default_value=.585
    return m
def rect(slot,u,v):
    a,b,c,d=ATLAS[slot]; pad=9 if slot in COLORS else 4
    return ((a+pad+u*(c-a-2*pad))/S,1-(d-pad-v*(d-b-2*pad))/S)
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
        name='Public hall / '+name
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
    def board(self,c,size,slot,border='worn',corner=.024):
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
            self.face((v[i],v[j],u[j],u[i]),'birch')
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


def envelope(g):
    g.pose()
    g.box((0,0,-.0125),(8.105,5.665,.025),'stone',top='floor')
    # All board/rail ends stop either at the perpendicular return or clear of the entry.
    for x,y,a,L in [(0,Y,0,2*X-.02),(X,0,-pi/2,2*Y),(-X,0,pi/2,2*Y),
                    (-2.486,-Y,pi,3.110),(2.486,-Y,pi,3.110)]:
        g.pose(x,y,0,a)
        N=max(1,round(L/2.1))
        for j in range(N):
            xp=((j+.5)/N-.5)*L
            g.front(xp,-.016,.374,L/N,.739,'lining')
        for depth,z,h,slot in ((.050,.046,.092,'blueblack'),(.052,.100,.017,'blue'),
                               (.043,.717,.043,'navy'),(.055,.743,.018,'blue')):
            size=L if abs(x)==X else L-(depth-.010)*(2 if y>0 else 1)
            off=0 if y>0 or abs(x)==X else math.copysign((depth-.010)*.5,x)
            # Leave the jamb ends exposed; wall returns cover all other ends.
            hidden=(2,) if y<0 else (1,2,3)
            if z==.046:hidden+=(4,5)
            g.box((off,-depth*.5,z),(size,depth,h),slot,buried=hidden)
    # Thin plaster cornice and shadow bead, two rectangular light diffusers.
    for x,y,a,L in [(0,Y,0,2*X),(X,0,-pi/2,2*Y),(-X,0,pi/2,2*Y),(0,-Y,pi,2*X)]:
        g.pose(x,y,0,a)
        for dep,z,h,cl in ((.086,H-.024,.048,'ivory'),(.045,H-.062,.028,'plaster')):
            g.box((0,-dep*.5,z),(L-(0 if x else 2*dep),dep,h),cl,buried=(1,2,3,4))
    for x,y in ((-1.88,-1.15),(-1.88,1.20),(1.88,-1.15),(1.88,1.20)):
        g.pose(x,y,0)
        g.box((0,0,H-.027),(1.03,.237,.054),'chrome',buried=(4,))
        g.box((0,0,H-.066),(.985,.206,.032),'white',buried=(4,))
        for x1 in (-.417,.417):g.box((x1,0,H-.068),(.022,.217,.041),'bone',buried=(4,))
    # Internal woven roller blinds at four different heights; west radiators.
    for i,(x,y,a,w,h) in enumerate([(-2.52,-Y,pi,1.70,.345),(2.52,-Y,pi,1.70,.416),
                                   (-X,-1.43,pi/2,1.5,.317),(-X,1.43,pi/2,1.5,.585)]):
        g.pose(x,y,0,a)
        g.rod((-w*.5-.06,-.157,2.473),(w*.5+.06,-.157,2.473),.043,'bone',8)
        g.front(0,-.188,2.475-h*.5,w,h,'shade')
        g.box((0,-.188,2.475-h),(w+.013,.024,.024),'oakline')
        for q in (-1,1):
            g.box((q*(.5*w+.057),-.085,2.48),(.025,.165,.081),'bone')
        g.rod((.5*w+.026,-.158,2.471),(.5*w+.026,-.158,1.579),.003,'bone',4,caps=False)
        g.rod((.5*w+.026,-.158,1.591),(.5*w+.026,-.158,1.522),.011,'rim',5,.015)
        if i==0 or i==3:continue
        g.box((0,-.108,.382),(1.21,.086,.447),'stone')
        for j in range(16):
            u=(j-7.5)*.074
            g.box((u,-.163,.384),(.063,.063,.465),'ivory')
        for z in (.155,.603):
            g.rod((-.635,-.123,z),(.645,-.123,z),.030,'bone',6)
            g.rod((.627,-.123,z),(.627,0,z),.016,'chrome',5,caps=False)
        g.box((.633,-.126,.632),(.044,.047,.039),'chrome')
    g.pose()
    g.box((-.551,-.282,.003),(2.55,1.574,.006),'wine',top='kilim')

def signage(g):
    # Rear plaque, solid mahogany backing with an ivory reveal and brass fasteners.
    g.pose(-.32,Y,0)
    z=1.892
    g.box((0,-.029,z),(3.122,.058,.979),'walnut')
    g.box((0,-.063,z),(3.059,.021,.920),'grip')
    g.frame(0,-.071,z,3.094,.955,.017,'gold')
    g.front(0,-.0745,z,3.05,.908,'sign')
    for i in (-1,1):
        for j in (-1,1):
            g.rod((i*1.48,-.071,j*.403+z),(i*1.48,-.085,j*.403+z),.013,'shine',6)
    g.pose(1.818,Y,2.04)
    g.rod((0,0,0),(0,-.061,0),.239,'navy',28,caps='end')
    g.rod((0,-.059,0),(0,-.071,0),.223,'gold',28,caps='end')
    g.round_sign(0,-.073,0,.213,'clock',28)
    g.pose(-2.905,Y,0)
    g.box((0,-.025,1.76),(1.339,.046,1.066),'walnut')
    g.frame(0,-.058,1.76,1.332,1.056,.041,'worn')
    g.box((0,-.050,1.76),(1.26,.007,.985),'paper')
    g.front(0,-.055,1.76,1.136,.855,'art')
    g.frame(0,-.057,1.76,1.161,.879,.012,'gold')
    g.pose(X,-.447,0,-pi/2)
    g.box((0,-.027,1.682),(1.478,.051,1.295),'oak')
    g.frame(0,-.065,1.682,1.485,1.299,.034,'worn')
    g.front(0,-.055,1.682,1.425,1.251,'info')
    # One actual pair of pins, and a tipped visitor form catching the side light.
    for q in (-1,1):
        g.rod((.4*q,-.052,2.014),(.4*q,-.069,2.014),.013,'brick',6)

def counter(g):
    # Visitor counter with carved apron; wheelchair-accessible return to the east.
    g.pose(-.55,0,0)
    g.box((0,.991,.065),(2.594,.603,.130),'blueblack')
    g.box((0,.986,.135),(2.687,.690,.039),'walnut')
    g.box((0,.978,.437),(2.68,.671,.571),'walnut')
    g.box((0,.745,.863),(2.679,.204,.354),'walnut')
    g.box((0,.706,.569),(2.676,.156,.814),'dark',buried=(2,4,5))
    for side in (-1,1):
        g.box((side*1.315,1.011,.543),(.066,.768,.981),'walnut')
        g.box((side*1.261,.615,.57),(.132,.044,.816),'oak')
        g.box((side*1.258,.588,.57),(.033,.016,.816),'birch')
    # Relief end panels flank a routed inlay. Avoid the close parallel slat alias at oblique views.
    for k in (-1,1):
        g.front(k*.946,.625,.566,.476,.804,'stripe')
        for j in (-1,1):
            g.box((k*.945+j*.242,.603,.568),(.037,.047,.816),'worn')
    g.box((0,.607,.567),(1.377,.045,.795),'oak')
    g.front(0,.582,.567,1.282,.701,'marquetry')
    g.frame(0,.578,.567,1.285,.711,.018,'birch')
    # Local mountain motif cut into a raised, blue porcelain roundel.
    g.rod((0,.582,.567),(0,.559,.567),.237,'gold',24,caps='end')
    g.rod((0,.560,.567),(0,.548,.567),.222,'navy',24,caps='end')
    for pts in [[(-.158,-.082),(-.049,.069),(.04,-.055)],[(.006,-.011),(.058,.047),(.158,-.082)],
                 [(-.106,-.106),(.106,-.106)]]:
        for (x,z),(xx,zz) in zip(pts,pts[1:]):
            g.rod((x,.542,.567+z),(xx,.542,.567+zz),.010,'shine',5,caps=True)
    g.rod((.038,.549,.668),(.038,.536,.668),.031,'shine',12,caps='end')
    for z in (.155,.971):
        g.box((0,.619,z),(2.708,.092,.055),'walnut')
        g.box((0,.572,z+.006),(2.642,.012,.012),'gold')
    g.box((0,.758,1.012),(2.754,.388,.061),'worn')
    # Thin inset running below the rounded lip, stopping before each bevel.
    g.front(0,.512,1.058,2.713,.010,'gold')
    g.board((0,.751,1.064),(2.846,.475,.052),'oak','rim',.062)
    g.board((0,1.161,.739),(2.694,.583,.044),'oak','rim',.026)
    # Accessible low face: 1.13 clear width, .70+ clear height below the writing top.
    g.pose()
    g.board((1.478,.974,.749),(1.331,.874,.053),'oak','rim',.064)
    g.front(1.478,.5355,.744,1.19,.010,'gold')
    g.box((2.034,1.021,.357),(.096,.726,.714),'walnut')
    g.box((2.038,1.021,.076),(.111,.744,.152),'navy')
    g.box((2.036,1.021,.717),(.124,.76,.033),'worn')
    g.box((1.419,1.327,.555),(1.237,.048,.313),'walnut')
    g.box((1.422,1.295,.407),(1.225,.022,.022),'dark')

def settee(g):
    # A four-place waiting bench with separate worn leather pads and bent timber arm rails.
    g.pose(3.662,-.57,0,-pi/2)
    for y in (-.178,.191):g.box((0,y,.354),(2.378,.045,.069),'grip')
    for x in (-1.158,0,1.158):
        for y in (-.209,.205):
            g.rod((x,y*1.09,.015),(x,y*.82,.369),.029,'navy',6,.025,caps=False)
            g.rod((x,y*1.09,0),(x,y*1.09,.041),.032,'black',6)
        g.box((x,0,.356),(.051,.48,.072),'blueblack')
        g.rod((x,.174,.361),(x,.266,.839),.020,'navy',6)
        if x:
            g.rod((x,-.176,.353),(x,-.171,.607),.019,'navy',6,caps=False)
            g.box((x,.012,.609),(.068,.476,.042),'oak')
            g.rod((x,.184,.358),(x,.20,.604),.019,'navy',6,caps=False)
    g.box((0,.267,.774),(2.373,.032,.044),'grip')
    for i in range(4):
        x=(i-1.5)*.566
        g.board((x,0,.402),(.548,.473,.032),'walnut','worn',.028)
        g.board((x,-.002,.444),(.534,.462,.055),'fold','seat',.039)
        w=.259
        ring=[(-w+.025,.525),(w-.025,.525),(w,.551),(w,.851),(w-.035,.886),(-w+.035,.886),(-w,.851),(-w,.551)]
        front=g.add([(u+x,.137+(z-.526)*.19,z) for u,z in ring])
        back=g.add([(u+x,.183+(z-.526)*.19,z) for u,z in ring])
        uv=[(.5+u/(2*w),(z-.525)/.361) for u,z in ring]
        g.face(front,'fold',uv);g.face(back[::-1],'walnut',uv[::-1])
        for j in range(8):
            k=(j+1)%8;g.face((front[j],back[j],back[k],front[k]),'seat')
    # A compact, matching visitor chair behind the desk.
    g.pose(-.620,1.874,0,-.18)
    for x in (-.216,.216):
        for y in (-.212,.213):
            g.rod((x,y,.008),(x*.83,y*.88,.413),.022,'worn',5,.03)
        g.rod((x*.84,.194,.378),(x,.25,.931),.021,'worn',5)
    g.board((0,0,.426),(.526,.478,.058),'fold','seat',.038)
    g.box((0,.232,.769),(.492,.065,.318),'seat')
    g.front(0,.198,.769,.487,.308,'fold')

def papers(g):
    def stack(size=.018):
        g.box((0,0,size/2),(.216,.297,size),'paper',top='form')
    g.pose(1.35,.905,.7755,-.078)
    g.box((0,0,.006),(.469,.369,.012),'worn',top='leather')
    g.pose(1.391,.884,.7875,-.157);stack(.007)
    g.pose(1.385,.878,.7945,-.247)
    g.box((0,0,.0007),(.21,.289,.0014),'ivory',top='form')
    g.pose(1.222,.867,.7875,-.378)
    g.rod((0,-.077,.005),(0,.063,.005),.0053,'navy',6)
    g.rod((0,.063,.005),(0,.083,.005),.005,'chrome',6,.001)
    # Staggered forms on a solid leather visitor pad and one gently canted pencil.
    g.pose(-.347,.732,1.09,.027)
    g.box((0,0,.005),(.594,.373,.010),'dark',top='blotter')
    g.pose(-.377,.728,1.10,.13);stack(.015)
    g.pose(-.378,.723,1.115,-.033);stack(.001)
    g.pose(-.146,.727,1.10,.312)
    g.rod((0,-.081,.005),(0,.067,.005),.005,'ochre',5)
    g.rod((0,.067,.005),(0,.084,.005),.005,'birch',5,.0006)
    # The empty cup has its own inner surface. The compact pencil pot is separate.
    g.pose(-1.545,1.207,.761)
    g.rod((0,0,0),(0,0,.013),.075,'bone',12,.089)
    g.rod((0,0,.013),(0,0,.102),.032,'ivory',12,.047,caps=False)
    g.rod((0,0,.102),(0,0,.016),.042,'bone',12,.03,caps=False)
    g.rod((0,0,.093),(0,0,.099),.047,'blue',12,caps=False)
    for a,b in [((.04,0,.084),(.075,0,.080)),((.075,0,.080),(.079,0,.046)),((.079,0,.046),(.036,0,.039))]:
        g.rod(a,b,.007,'ivory',5,caps=False)
    g.pose(.424,.822,1.09)
    g.rod((0,0,0),(0,0,.103),.045,'teal',12,.051,caps='end')
    g.rod((0,0,.1),(0,0,.108),.054,'gold',12)
    g.rod((0,0,.108),(0,0,.109),.047,'soil',12,caps='end')
    rng=random.Random(713)
    for j,cl in enumerate(('rose','ochre','black','sky','ivory','navy')):
        x=.025*cos(j*2*pi/6); y=.025*sin(j*2*pi/6);z=rng.uniform(.168,.224)
        g.rod((x,y,.103),(x*1.93,y*1.93,z),.0055,cl,5,caps=False)
        g.rod((x*1.93,y*1.93,z),(x*2.13,y*2.13,z+.013),.0055,'birch',5,.00075,caps=False)
    g.pose(1.842,1.137,.7755,.03)
    g.box((0,0,.017),(.273,.358,.034),'walnut')
    for x in (-.126,.126):
        g.box((x,0,.059),(.018,.354,.066),'rim')
    g.box((0,.167,.063),(.271,.022,.063),'worn')
    g.pose(1.834,1.137,.8095,.043);stack(.046)

def service_workflow(g):
    # Two shallow wall-mounted cabinets above the counter, no footprint
    # in the visitor aisle, and an open shelf sized for district ledgers.
    g.pose(2.68,2.821,0)
    g.box((0,-.118,1.33),(1.08,.236,.57),'walnut')
    g.front(0,-.240,1.33,1.04,.51,'oak')
    for j in (-1,1):
        x=.263*j
        g.frame(x,-.250,1.328,.456,.449,.018,'rim')
        for k in (-1,1):
            g.rod((x+k*.207,-.251,1.328-.144),(x+k*.207,-.272,1.328-.106),.010,'brass',5)
        g.box((x,-.277,1.356),(.112,.018,.038),'brass')
        g.front(x,-.287,1.356,.086,.020,'paper')
    g.box((0,-.145,1.655),(1.129,.306,.034),'worn')
    g.box((0,-.145,1.957),(1.129,.306,.037),'oak')
    for j in (-1,0,1):
        g.box((j*.539,-.145,1.806),(.034,.277,.285),'worn')
    rng=random.Random(97461)
    for i in range(15):
        x=-.453+i*.064+rng.uniform(-.007,.007)
        h=rng.uniform(.162,.243); z=1.673+h/2
        tint=('teal','navy','rose','leather','sage')[i%5]
        g.box((x,-.124,z),(.046,.207,h),tint)
        g.box((x,-.233,z),(.049,.016,h),tint)
        g.box((x,-.244,z+h*.31),(.036,.008,.041),'paper')
        g.box((x,-.244,z-h*.36),(.044,.007,.008),'gold')
        g.box((x,-.015,z),(.033,.007,h*.96),'ivory')
    # Accessible low section stays clear; slim slanted queue display is on
    # the higher existing counter. Devices are part of the original batch.
    g.pose(.512,.871,1.090,-.10)
    g.board((0,0,.011),(.22,.168,.022),'seat','navy',.024)
    g.rod((0,.017,.019),(0,.012,.119),.018,'dark',6)
    g.box((0,0,.212),(.155,.050,.192),'grip')
    g.frame(0,-.028,.212,.149,.180,.007,'navy')
    g.front(0,-.031,.212,.135,.166,'service')
    g.pose(-.124,1.110,.763,-.13)
    g.board((0,0,.022),(.40,.255,.044),'grip','dark',.022)
    for x in (-.173,.173):
        g.box((x,0,.059),(.022,.225,.034),'navy')
    for i in range(3):
        g.box((0,-.054+i*.044,.049+i*.008),(.32,.131,.014),'paper',top='form')
    g.pose(.928,1.184,.7755,.08)
    g.box((0,0,.013),(.082,.072,.026),'grip')
    g.rod((0,0,.027),(0,0,.076),.012,'rim',7,.017)
    g.rod((0,0,.068),(0,0,.104),.024,'walnut',9,.017)
    g.pose(2.005,.882,.7755,-.12)
    g.board((0,0,.009),(.174,.13,.018),'walnut','rim',.014)
    g.box((0,0,.029),(.156,.105,.026),'seat')
    g.box((0,-.02,.042),(.111,.052,.004),'paper',top='form')

def desk_lamp(g):
    # Enamel cone and adjusting brass elbow, visibly grounded in the timber.
    g.pose(-1.569,.763,1.09,.23)
    g.rod((0,0,0),(0,0,.029),.112,'lamp',14,.089,caps='end')
    g.rod((0,0,.029),(0,0,.041),.074,'gold',12,.063,caps='end')
    g.rod((0,0,.041),(-.057,.013,.347),.013,'brass',8,caps=False)
    g.rod((-.057,.013,.347),(.182,0,.491),.010,'gold',7,caps=False)
    g.rod((-.057,-.012,.347),(-.057,.034,.347),.025,'lamp',8)
    g.rod((.164,0,.518),(.21,0,.453),.036,'gold',9)
    g.rod((.192,0,.478),(.250,0,.365),.053,'lamp',16,.137,caps=False)
    g.rod((.249,0,.367),(.253,0,.356),.141,'gold',16,.140)
    g.rod((.253,0,.356),(.254,0,.354),.127,'white',16)
    g.rod((.254,0,.359),(.264,0,.329),.047,'ivory',9,.031)

def greenery(g,seed,scale=1,n=18):
    r=random.Random(seed);s=scale
    g.rod((0,0,0),(0,0,.041*s),.19*s,'clay',12,.209*s,caps='end')
    g.rod((0,0,.041*s),(0,0,.39*s),.142*s,'pot',12,.213*s,caps=False)
    g.rod((0,0,.355*s),(0,0,.417*s),.229*s,'potrim',12,.236*s)
    g.rod((0,0,.417*s),(0,0,.421*s),.204*s,'soil',12,caps='end')
    # Broad, arced leaves use a raised central vein and a two-part longitudinal bend.
    for i in range(n):
        t=i*2.4+r.uniform(-.21,.21); w=r.uniform(.056,.095)*s
        u,v=cos(t),sin(t);h=(.66+i/n*.82+r.uniform(-.078,.052))*s
        far=(.464-i/n*.233+r.uniform(-.062,.029))*s
        low=(.054*s*u,.054*s*v,.411*s);high=(u*far*.27,v*far*.27,h-.168*s)
        g.rod(low,high,.006*s,'moss',4,caps=False)
        verts=[]
        for l,span,z in ((.27,.033,h-.177*s),(.54,.96,h-.047*s),(.82,.72,h), (1.,.024,h-r.uniform(.017,.087)*s)):
            verts.extend([(u*far*l-w*k*v*span,v*far*l+w*k*u*span,z+(.037*s*span if not k else 0)) for k in (-1,0,1)])
        ids=g.add(verts)
        for a in range(3):
            for k in (0,1):
                q=3*a+k;uv=[(k*.5,a/3),(k*.5,(a+1)/3),((k+1)*.5,(a+1)/3),((k+1)*.5,a/3)]
                g.face([ids[q],ids[q+3],ids[q+4],ids[q+1]],'leaf',uv,True)

def dresser(g):
    # A small walnut sideboard and bound public reading matter under the landscape.
    g.pose(-2.91,2.568,0)
    g.box((0,0,.061),(1.264,.361,.122),'dark')
    g.box((0,0,.413),(1.362,.405,.631),'walnut')
    g.board((0,0,.742),(1.449,.458,.045),'oak','worn',.037)
    for i in (-1,1):
        g.box((i*.332,-.218,.412),(.643,.038,.568),'oak')
        g.frame(i*.332,-.245,.412,.568,.498,.016,'rim')
        g.rod((i*.077,-.23,.57),(i*.077,-.282,.57),.021,'gold',7)
    g.pose(-3.334,2.477,.7645);greenery(g,42,.367,11)
    g.pose(-2.544,2.551,.7645,-.12)
    g.box((0,0,.019),(.288,.23,.038),'paper')
    g.box((0,0,.040),(.291,.232,.005),'navy')
    g.pose(-2.548,2.533,.807,.129)
    g.box((0,0,.016),(.30,.226,.032),'bone')
    g.box((0,0,.034),(.303,.23,.005),'rose')
    g.pose(-3.471,.342,0);greenery(g,177,1.035,20)
    g.pose(3.177,2.193,0);greenery(g,129,1.23,23)

def build():
    g=Batch()
    envelope(g);signage(g);counter(g);settee(g);papers(g);desk_lamp(g);dresser(g);service_workflow(g)
    ob=g.put('Public reception and waiting seats',surface())
    ob['scope']='Original visitor-area furnishings and fitted floor only'
    ob['seats']=4
    bpy.context.view_layer.update()
    return ob
