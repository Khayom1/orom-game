"""Bake the town plan into one metre-aligned pavement/material mask.
Run from any cwd with Python 3 + Pillow. No external photographs or files.
The red/green/blue fields are surface pigment, alpha marks the stone apron.
"""
from math import sin, cos, pi, hypot
from pathlib import Path
import re
from PIL import Image, ImageDraw

root = Path(__file__).resolve().parents[1]
layout = (root / "game/rural_layout.gd").read_text(encoding="utf-8")
network = layout.split('const CHASHMASOR_STREETS := [')[1].split('\n]')[0]
roads = []
for w, body in re.findall(r'"width":([\d.]+),"points":\[(.*?)\]', network, re.S):
    points = [(float(x), float(z)) for x, z in re.findall(r'Vector3\(([\d.]+),[\d.]+,([\d.]+)\)', body)]
    roads.append((points, float(w)))
assert len(roads) == 3 and all(len(q) >= 2 for q, _ in roads)
paths = layout.split('const CHASHMASOR_WALKS := [')[1].split('\n]')[0]
walks = [(float(x),float(z)) for x,z in re.findall(r'Vector2\(([\d.]+),([\d.]+)\)', paths)]
walks = list(zip(walks[::2],walks[1::2]))
assert len(walks) == 9
# 80 by 96 m; use a 3x authoring lattice for soft curbs and paint.
n = 48
im = Image.new("RGBA", (80*n,96*n))
pen = ImageDraw.Draw(im)
def xy(x,z): return (round((x-240)*n),round((z-1482)*n))
def mm(d): return max(1,round(d*n))
def box(a,b,c,d,color,r=0):
    pen.rounded_rectangle((xy(a,b),xy(c,d)),radius=mm(r) if r else 0,fill=color)
def circ(x,z,r,color):
    pen.ellipse((xy(x-r,z-r),xy(x+r,z+r)),fill=color)
def line(p,w,color,ends=True):
    pen.line([xy(*q) for q in p],fill=color,width=mm(w),joint="curve")
    for x,z in p if ends else p[1:-1]:
        circ(x,z,w/2,color)
def banded(a,b,c,d,pigment,r=0.25):
    box(a,b,c,d,edge,r)
    box(a+.16,b+.16,c-.16,d-.16,pigment,max(0,r-.16))
def star(x,z,r,pigment,points=8):
    v=[]
    for j in range(2*points):
        t=pi*j/points
        rad=r*(1 if j%2==0 else .635)
        v.append(xy(x+rad*cos(t),z+rad*sin(t)))
    pen.polygon(v,fill=pigment)
def medallion(x,z,r):
    for scale,pigment in [(1,edge),(.93,ochre),(.86,cream),(.81,lapis),(.745,cream),(.704,terracotta)]:
        circ(x,z,r*scale,pigment)
    for j in range(16):
        t=2*pi*j/16
        circ(x+r*.636*cos(t),z+r*.636*sin(t),r*.04,cream)
    for scale,pigment in [(.655,cream),(.543,lapis),(.365,ochre),(.207,cream)]:
        star(x,z,r*scale,pigment)

cream="#ded1af"; paver="#c7b998"; edge="#8c826c"; terracotta="#ab6545"
lapis="#42746e"; ochre="#ca9957"; asphalt="#626463"; white="#eee8d1"
# Paved edge lanes go down before the green inner gardens.
for pts,half in roads[:2]:
    for extra,color in [(1.14,edge),(.98,paver),(.42,terracotta),(.29,cream)]:
        line(pts,2*(half+extra),color)
for a,b in walks:
    for w,color in [(2.32,edge),(2.05,paver),(1.50,cream)]:
        line([a,b],w,color)
banded(265.22,1482,274.27,1487.99,paver)
banded(290.5,1482,299.5,1488,paver)
banded(275.1,1506.0,289.5,1511.28,cream,.72)
banded(268.7,1527.18,291.3,1533.4,paver)
banded(277.78,1530,282.22,1559.2,cream)
banded(267.9,1556.5,291.75,1558.7,cream)
banded(296.0,1537.55,299.87,1544.8,paver)
banded(294.72,1539.9,297.8,1542.35,cream)
# Room for all four doors at the cross axis and a shady promenade.
banded(258.0,1528.27,301.20,1531.73,cream,.24)
banded(260.1,1518.11,299.95,1520.39,paver)
for x in (277.97,282.03): line([(x,1532.9),(x,1557)],.12,terracotta)
for z in (1527.52,1532.99):
    line([(269,z),(291,z)],.21,lapis)
    for i in range(11):
        star(270+i*2,z,.26,ochre,4)
for x in (271.52,288.48):
    medallion(x,1530.23,1.14)
medallion(280,1530.23,2.29)
medallion(280,1508.5,1.60)
for z in (1537.75,1544.1):
    banded(272.52,z-.89,288.2,z+.89,cream,.38)
banded(271.96,1538.57,277.54,1543.6,paver,.74)
for d,color in [(3.95,edge),(3.79,paver),(3.38,cream),(3.24,lapis),(3.055,cream),(2.40,paver)]:
    circ(285.7,1540.4,d,color)
for j in range(12):
    t=j*pi/6
    star(285.7+2.76*cos(t),1540.4+2.76*sin(t),.245,terracotta,4)
# Side-garden approaches, loop gateways and a small visitor parking court.
for z in [1502.4,1550.4]:
    line([(258.5,z),(262.73,z)],2,cream,False)
for z in [1509.6,1557.6]:
    line([(297.27,z),(301.5,z)],2,cream,False)
banded(301.48,1482.2,317.63,1495.45,paver,.75)
box(301.86,1482.53,317.26,1494.44,asphalt,.48)
# Two compact carriageways bypass the market; no motor paint down its aisle.
roads.extend([([(280,1481),(280,1495.25)],3.30), ([(280,1572),(280,1579)],3.30)])
for ext,col in [(.225,edge),(.115,cream),(0.0,"#525756"),(-.20,asphalt)]:
    for pts,half in roads:
        line(pts,2*(half+ext),col)
for pts,half in roads[:2]:
    for side in (-1,1):
        verts=[]
        for i,(x,z) in enumerate(pts):
            a=pts[max(i-1,0)]
            b=pts[min(i+1,len(pts)-1)]
            dx=b[0]-a[0]; dz=b[1]-a[1]
            k=side*(half-.29)/hypot(dx,dz)
            verts.append((x+dz*k,z-dx*k))
        line(verts[1:-1],.105,"#d2cab0",False)
# South driveway merges into a single continuous road, not a walled T.
line([(280,1485.8),(316,1485.8)],3.28,asphalt,False)
box(301.86,1482.53,317.26,1494.44,asphalt,.48)
for x in [303.25,306.25,309.25,312.25,315.25]:
    line([(x,1488.63),(x,1494.1)],.103,white,False)
line([(303.25,1494.05),(315.25,1494.05)],.103,white,False)
# Marked pedestrian crossings where people actually cross each street.
for x,z in [(271.65,1502.4),(293.35,1509.6),(266.4,1519.25),(293.6,1519.25),
            (268,1530),(292,1530),(266.63,1550.4),(292.8,1557.6),(280,1483.11)]:
    count=9 if z<1490 else 6
    for j in range(count):
        xi=x+(j-(count-1)/2)*.61
        box(xi-.158,z-.86,xi+.158,z+.86,white)
for j in range(5):
    z=1484.6+j*.60
    box(294.1,z-.16,295.9,z+.16,white)
for z in (1488.54,1492.6,1573.28,1576.87): box(279.948,z-.82,280.052,z+.82,white)
# Stop position is explicitly a shelter; no invented departure schedule.
for z in (1538,1539.4,1540.8,1542.2,1543.6):
    line([(294.05+(z-1538)*.10,z),(294.13+(z-1538)*.10,z+.8)],.17,ochre)
# The building surfaces have their own pavers and the hospital its own ramp.
clear=(0,0,0,0)
for rect in [(269.02,1511.27,290.98,1527.23),(250.63,1482.06,259.37,1486.50),
             (265.51,1488.03,273.99,1494.97),(290.76,1488.03,299.24,1494.97)]:
    box(*rect,clear)
# compact lossless control surface (not a baked-light screenshot)
out=root / 'assets/town/chashmasor_paving.png'
out.parent.mkdir(parents=True,exist_ok=True)
im.resize((1280,1536),Image.Resampling.LANCZOS).quantize(216, method=Image.Quantize.FASTOCTREE).save(out, optimize=True)
print(out,out.stat().st_size)
