"""In-house dial, panel legends and upholstery pattern; no reference photographs are sampled."""
from PIL import Image,ImageDraw,ImageFont
from pathlib import Path
from math import *
from random import Random
O=Path(__file__).resolve().parent
FONT='/usr/share/fonts/truetype/dejavu/DejaVuSansCondensed.ttf'
BOLD='/usr/share/fonts/truetype/dejavu/DejaVuSansCondensed-Bold.ttf'
A=Image.new('RGB',(2048,1024),(24,26,28));d=ImageDraw.Draw(A)
def label(x,y,s,t,color=(225,225,214),bold=False):
 d.text((x,y),t,font=ImageFont.truetype(BOLD if bold else FONT,s),fill=color,anchor='mm')
def radial(cx,cy,r,a):return (cx+r*cos(radians(a)),cy+r*sin(radians(a)))
for g in range(2):
 cx=200+400*g; cy=200
 for r in range(199,0,-1):
  k=int(18+8*(1-r/200))
  d.ellipse((cx-r,cy-r,cx+r,cy+r),fill=(k,k+1,k+2))
 maxv=(8,140)[g]; intervals=(40,70)[g]
 for i in range(intervals+1):
  a=145+250*i/intervals; big=i%((5,10)[g])==0
  col=(225,86,56) if g==0 and i>32 else (238,228,211) if big else (175,172,164)
  d.line((radial(cx,cy,174,a),radial(cx,cy,153 if big else 165,a)),fill=col,width=4 if big else 2)
  if big:label(*radial(cx,cy,132,a),24,str(round(maxv*i/intervals)),bold=False)
 for j in range(21):
  a=145+250*j/20
  d.line((radial(cx,cy,106,a),radial(cx,cy,100,a)),fill=(128,126,117),width=2)
 label(cx,cy-45,14,'x1000 r/min' if not g else 'MPH')
 if g:label(cx,cy-18,10,'km/h',(172,170,164))
 d.rounded_rectangle((cx-64,cy+53,cx+64,cy+86),radius=3,fill=(132,93,47),outline=(54,44,26),width=2)
 label(cx,cy+70,18,'057182' if g else '24°C',(47,40,25))
for k in range(3):
 x=800+200*k; cx=x+100; cy=100
 d.ellipse((x,0,x+199,199),fill=(31,33,35))
 for j in range(17):
  a=140+260*j/16
  col=((62,128,183) if j<6 else (189,75,57) if j>10 else (193,193,183)) if k==2 else (200,199,186)
  d.line((radial(cx,cy,89,a),radial(cx,cy,80,a)),fill=col,width=4)
 vals=[['↗','↘','↑','↟','↥'],['0','1','2','3','4'],['C','•','•','•','H']][k]
 for j,t in enumerate(vals):label(*radial(cx,cy,63,140+65*j),19,t)
 label(cx,cy,17,['MODE','FAN','A/C'][k])
x0,y0,x1,y1=(0,410,800,740)
for yy in range(y0,y1):
 k=int(32+5*(1-(yy-y0)/(y1-y0)))
 d.line((x0,yy,x1,yy),fill=(k,k+1,k+2))
label(62,431,13,'PWR·VOL');label(738,431,13,'TUNE·FILE')
d.rounded_rectangle((130,445,667,457),radius=4,fill=(11,12,12));label(400,479,12,'MP3 / WMA')
d.rounded_rectangle((116,490,685,552),radius=4,fill=(13,15,14))
d.rounded_rectangle((124,495,678,546),radius=3,fill=(152,95,45))
label(247,521,27,'FM1    98.1',(58,39,26));label(603,523,22,'12:36',(61,43,27))
for yy,titles in [(582,['1','2','3','4','5','6']),(634,['AM','FM1','FM2','DISC','AUX','SCAN']),(692,['SEEK','TRACK','TEXT','TYPE','FOLDER','SETUP'])]:
 for j,t in enumerate(titles):
  xx=62+114*j
  d.rounded_rectangle((xx,yy-18,xx+103,yy+18),radius=4,fill=(27,29,30),outline=(68,68,65),width=2)
  label(xx+51,yy,16,t)
for k in range(2):
 x=820+280*k
 d.rounded_rectangle((x,420,x+274,589),radius=20,fill=(33,36,38),outline=(104,104,99),width=3)
 d.line((x+137,426,x+137,528),fill=(79,80,77),width=3)
 d.line((x+4,532,x+270,532),fill=(79,80,77),width=3)
 label(x+67,447,33,'+' if not k else '∧');label(x+67,505,30,'–' if not k else '∨')
 label(x+203,454,29,'∧' if not k else '◁');label(x+203,503,27,'∨' if not k else '▷')
 label(x+137,560,22,'MODE' if not k else 'DISP')
cx=1546;cy=96
d.ellipse((1450,0,1642,192),fill=(42,43,43))
for i in range(3):
 xx=1496+50*i
 d.line((xx,60,xx,129),fill=(224,223,212),width=4)
 label(xx,43,22,str(1+2*i));label(xx,149,22,['2','4','R'][i])
d.line((1496,96,1596,96),fill=(224,223,212),width=4)
d.rounded_rectangle((1450,217,1800,267),radius=6,fill=(33,34,34))
label(1624,242,18,'PASSENGER     AIR BAG',(169,142,94))
d.rounded_rectangle((1450,280,1700,328),radius=4,fill=(48,48,48))
label(1575,303,20,'SRS  AIRBAG',(87,87,84))
d.rounded_rectangle((1450,350,1900,441),radius=4,fill=(173,170,158))
d.rectangle((1456,356,1516,434),fill=(191,151,56));label(1486,396,24,'!')
label(1701,373,12,'WARNING    /    AVERTISSEMENT',(53,52,50),True)
for i,w in enumerate([285,322,277,303,234]):d.line((1535,386+i*7,1535+w,386+i*7),fill=(86,85,80),width=2)
A.save(O/'cabin_instruments.png',optimize=True)
R=Random(221009); n=128
T=Image.new('RGB',(n,n)); px=T.load()
for y in range(n):
 for x in range(n):
  col=(x//8)%2;row=(y//12+col)%2;wx=(x+(y//3)%2)%8;wy=(y+col*6)%12
  val=48+R.randint(-5,6)+(5 if (x+y)%2 else -4)
  if 1<=wx<=3 and 2<=wy<=8:val+=14+(4 if row else 0)
  if wx==6:val-=5
  px[x,y]=(val,val+1,val+2)
T.save(O/'cabin_woven.png',optimize=True)
