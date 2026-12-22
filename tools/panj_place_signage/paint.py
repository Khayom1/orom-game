"""Paint original, fictional enamel market lettering. No image downloads.
Usage: python tools/panj_place_signage/paint.py /absolute/temporary-fascia.png
DejaVu Sans Condensed Bold, installed locally. No font is shipped.
"""
from math import cos, sin, tau
from pathlib import Path
from random import Random
import sys
from PIL import Image, ImageDraw, ImageFont

W,H,S=768,128,3
rng=Random(6241181)
im=Image.new("RGB",(W*S,H*S),"#284843")
pen=ImageDraw.Draw(im)
def box(xy,fill): pen.rectangle(tuple(int(i*S) for i in xy),fill)
def line(xy,fill,n=1): pen.line([(round(x*S),round(y*S)) for x,y in xy],fill,width=max(1,round(n*S)),joint="curve")
def oval(xy,fill): pen.ellipse(tuple(round(i*S) for i in xy),fill)
def poly(xy,fill):pen.polygon([(round(x*S),round(y*S)) for x,y in xy], fill)
def lettering(t,x,y,height,w,col):
 f=ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSansCondensed-Bold.ttf",round(height*S))
 while pen.textbbox((0,0),t,font=f)[2]-pen.textbbox((0,0),t,font=f)[0]>w*S:f=ImageFont.truetype(f.path,f.size-1)
 b=pen.textbbox((0,0),t,font=f);pen.text((round(x*S-(b[0]+b[2])*.5),round(y*S-(b[1]+b[3])*.5)),t,font=f,fill=col,stroke_width=0)
# Bolted enamel, light face deliberately mounted under a deep, non-emissive canopy.
box((2,2,W-3,H-3),"#846440");box((4,4,W-5,H-5),"#234f4e");box((6.5,7,W-7.5,H-8),"#d8caad")
box((9,9,W-10,H-10),"#fbf1d1");box((9,93,W-10,117),"#24514e");box((9,92,W-10,93),"#ad7542")
# Independently drawn flower/seedhead, not a logo or coat of arms.
for cx in (53,W-53):
 cy=50
 for k in range(8):
  a=k*tau/8;ex,ey=cos(a),sin(a);tx,ty=-ey,ex
  poly([(cx+ex*24,cy+ey*24),(cx+ex*15+tx*4,cy+ey*15+ty*4),(cx+ex*8,cy+ey*8),(cx+ex*15-tx*4,cy+ey*15-ty*4)],"#9b5836")
  poly([(cx+ex*22,cy+ey*22),(cx+ex*15+tx*2,cy+ey*15+ty*2),(cx+ex*10,cy+ey*10)],"#cc9555")
 oval((cx-6.5,cy-6.5,cx+6.5,cy+6.5),"#2d6260");oval((cx-2.4,cy-2.4,cx+2.4,cy+2.4),"#d5ae67")
box((93,23,94,77),"#ba9a69");box((W-95,23,W-94,77),"#ba9a69")
lettering("БОЗОРИ ПАНҶ",W/2,51,85,W-210,"#152d2a")
lettering("МЕВА  •  НОН  •  САБЗАВОТ",W/2,105.5,20,W-275,"#f2e5c3")
for cx in [17,W-18]:
 for cy in [17,H-18]:
  oval((cx-2.8,cy-2.8,cx+2.8,cy+2.8),"#a18d68");oval((cx-1.9,cy-2.0,cx+1.9,cy+1.6),"#e6d5a6");line([(cx-1.2,cy+.5),(cx+1.1,cy-.7)],"#70634a",.7)
for i in range(190):
 x=rng.randrange(6,W-6);y=rng.choice([rng.uniform(3,9),rng.uniform(H-10,H-3)])
 line([(x,y),(x+rng.uniform(.5,2.5),y+rng.uniform(-.5,.5))],rng.choice(["#ad956b","#beb092","#6c6b53"]),.6)
im.resize((W,H),Image.Resampling.LANCZOS).save(sys.argv[1])
