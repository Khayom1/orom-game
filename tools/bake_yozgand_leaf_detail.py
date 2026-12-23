"""Original near-camera foliage cards: poplar, willow, orchard, solid bark UV."""
from math import cos, sin, atan2, pi, hypot
from pathlib import Path
from random import Random
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
# True 2x raster density of the original deterministic shape drawing.
# Do not upscale the old PNG: re-render the same leaves at the source geometry.
N = 2048
CARD = 1024

def xy(q):
    return tuple(round(v*N) for v in q)

def line(draw, points, width, tint):
    draw.line([xy(p) for p in points], tint, max(1,round(N*width)),joint="curve")

def leaf(draw, base, a, length, width, style, rr, sun, variant):
    v=(cos(a),sin(a)); n=(-v[1],v[0])
    def p(t,w):
        return (base[0]+(v[0]*t+n[0]*w)*length,base[1]+(v[1]*t+n[1]*w)*length)
    side=[.08,.52,1.,.88,.54,.17]
    if style==0: side=[.02,.72,1.,.90,.50,.15]
    if style==1: side=[.05,.47,.78,1.,.78,.32]
    t=[0.,.16,.35,.55,.72,.88]
    shape=[base]+[p(k,w*width*(1.+rr.uniform(-.06,.06))) for k,w in zip(t[1:],side[1:])]+[p(1,0)]
    shape += [p(k,-w*width*(1.+rr.uniform(-.08,.08))) for k,w in reversed(list(zip(t[1:],side[1:])))]
    value=round(min(247,max(99,190+sun+rr.uniform(-44,35))))
    warm=(value+7,value+5,value-6,255)
    dark=(max(0,value-20),max(0,value-16),max(0,value-24),255)
    draw.polygon([xy(q) for q in shape],warm)
    if len(shape)>6:
        draw.polygon([xy(q) for q in [base,shape[-1],shape[-2],shape[-3],p(.69,-.02*width),p(.97,0)]],dark)
    line(draw,[base,p(.47,.03*width),p(.89,0)],max(.0009,length*.008),(min(255,value+29),min(255,value+21),min(255,value+12),205))
    if variant%3!=1 and length>.05:
        for j in [1,2,3]:
            t0=.14+j*.15
            col=(min(255,value+9),min(255,value+7),max(0,value-2),210)
            line(draw,[p(t0,0),p(t0+.15,width*.62)],.0007,col)
            line(draw,[p(t0,0),p(t0+.13,-width*.62)],.0007,col)
    # Fine secondary veins/crease highlights live inside the original
    # polygon outline; no extra RNG calls, branches or silhouettes.
    if length>.045:
        vein=(min(255,value+4),min(255,value+2),max(0,value-5),248)
        hair=.00046 if style!=1 else .00039
        for j in range(2,7):
            t0=.11+j*.104
            splay=width*.28*sin(pi*t0)
            line(draw,[p(t0,0),p(t0+.105,splay)],hair,vein)
            line(draw,[p(t0+.02,0),p(t0+.115,-splay)],hair,vein)

def card(kind):
    rr=Random(78891+kind*304)
    im=Image.new("RGBA",(N,N),(255,255,255,0))
    d=ImageDraw.Draw(im)
    # Keep all silhouettes inset from the existing normalized UV guard.
    base=(.48,.94) if kind!=1 else (.49,.11)
    end=(.55,.06) if kind!=1 else (.48,.77)
    ctrl=(.43,.56) if kind!=1 else (.51,.42)
    line(d,[base,ctrl,end],.014,(156,140,112,255))
    points=[]
    for i in range(14):
        q=.12+i*.055
        start=tuple((1-q)**2*base[k]+2*q*(1-q)*ctrl[k]+q*q*end[k] for k in [0,1])
        sides=[-1,1] if i%3==1 else [(-1 if i%2==0 else 1)]
        for direction in sides:
            stretch=(sin(pi*q)**.84)*(.30 if kind!=1 else .365)*rr.uniform(.61,1.07)
            dx=direction*stretch
            dy=(-.17 if kind!=1 else .20)*rr.uniform(.43,1.10)*(1.0-.8*q)
            tip=(start[0]+dx,start[1]+dy)
            mid=(start[0]+dx*.44,start[1]+dy*.23)
            line(d,[start,mid,tip],.006*(1.03-q*.4),(148,133,107,255))
            points.append((start,mid,tip,q,direction))
    for cycle,(start,mid,tip,q,direction) in enumerate(points):
        for j in range(11 if kind==1 else 8):
            u=.13+j*(.069 if kind==1 else .095)
            node=tuple((1-u)**2*start[k]+2*u*(1-u)*mid[k]+u*u*tip[k] for k in [0,1])
            stemdir=atan2(tip[1]-start[1],tip[0]-start[0])
            flip=1 if j%2==0 else -1
            a=stemdir+flip*rr.uniform(.66,1.34)
            if kind==1:a=pi*.52+direction*rr.uniform(-.65,.38)
            size=(.073 if kind!=1 else .115)*rr.uniform(.70,1.49)*(1-.26*u)
            width=(.27,.099,.33)[kind]*rr.uniform(.85,1.17)
            leaf(d,node,a,size,width,kind,rr,13*(1-q),cycle+j)
        a=atan2(tip[1]-start[1],tip[0]-start[0])
        leaf(d,tip,a,.066,.23 if kind!=1 else .105,kind,rr,16,cycle)
    return im.resize((CARD,CARD),Image.Resampling.LANCZOS)

atlas=Image.new("RGBA",(CARD*4,CARD),(255,255,255,255))
for i in range(3):atlas.paste(card(i),(CARD*i,0))
atlas.save(ROOT/"assets/yozgand_real/yozgand_leafatlas.png",optimize=True)
