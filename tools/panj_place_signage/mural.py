"""Original caption for the Panj school study of a landscape, NOT a map survey.
Render to a temporary PNG; no runtime text, font or private imagery required.
"""
from PIL import Image,ImageDraw,ImageFont
import sys
s=3;w,h=288,48
im=Image.new("RGB",(w*s,h*s),"#a98854");d=ImageDraw.Draw(im)
d.rounded_rectangle((2*s,2*s,(w-3)*s,(h-3)*s),radius=6*s,fill="#304a46",outline="#f1d29c",width=1*s)
f=ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSansCondensed-Bold.ttf",33*s)
txt="ТОҶИКИСТОН";box=d.textbbox((0,0),txt,font=f);d.text(((w*s-box[0]-box[2])/2,(h*s-box[1]-box[3])/2),txt,font=f,fill="#f8e7c9")
im.resize((w,h),Image.Resampling.LANCZOS).save(sys.argv[1])
