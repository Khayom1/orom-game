"""Compare only actual fixed-camera district captures; no sharpener or AI score.
Run: python compare.py BEFORE_DIR AFTER_DIR OUTPUT_DIR
Optional review board contains OROM-only frames; Rockstar assets never included.
"""
from pathlib import Path
import json,sys,math
from PIL import Image, ImageDraw, ImageFont
import numpy as np
before,after,out=map(Path,sys.argv[1:4]);out.mkdir(exist_ok=True,parents=True)
def traces(p):
 return {v["key"]:v for line in (p/"capture.log").read_text().splitlines() if line.startswith("SPRINT_VIEW ") for v in [json.loads(line.split(" ",1)[1])]}
a,b=traces(before),traces(after);pairs=sorted(set(a)&set(b));result={}
for key in pairs:
 assert all(a[key][k]==b[key][k] for k in ("pose","fov","pixels","quality","source","scale","msaa","renderer","gpu")),(key,"unmatched views")
 assert a[key]['scale']==b[key]['scale']==1.0
 result[key]={"before":a[key],"after":b[key]}
def quad(points):
 eye=np.array([1.4,1.62,12.65]);look=np.array([-.8,1.12,1.2]);v=look-eye;v/=np.linalg.norm(v);r=np.cross(v,[0,1,0]);r/=np.linalg.norm(r);u=np.cross(r,v);s=360/math.tan(math.radians(61/2))
 return [c for point in points for d in [np.array(point)-eye] for c in (640+s*d.dot(r)/d.dot(v),360-s*d.dot(u)/d.dot(v))]
def sample(path):
 im=Image.open(path).convert("RGB"); # Main enamel letters only, same physical face both times (no sky/roof/hardware).
 points=[[-2.11,4.225,6.735],[-2.11,3.895,6.735],[2.11,3.895,6.735],[2.11,4.225,6.735]]
 crop=im.transform((768,80),Image.Transform.QUAD,quad(points),resample=Image.Resampling.BILINEAR)
 x=np.array(crop,dtype=float)/255;lin=np.where(x<=.04045,x/12.92,((x+.055)/1.055)**2.4);L=lin@np.array([.2126,.7152,.0722]);p10,p90=np.percentile(L,[10,90])
 return {"scene_relative_luma_p10":round(float(p10),5),"scene_relative_luma_p90":round(float(p90),5),"p90_p10_ratio_with_0.05_floor":round(float((p90+.05)/(p10+.05)),3)}
if "bazaar" in pairs:result["bazaar"]["face_readout"]={k:sample(d/"bazaar.png") for d,k in ((before,"before"),(after,"after"))}
(out/"matched-frames.json").write_text(json.dumps(result,ensure_ascii=False,indent=2)+"\n")
want=[k for k in ["bazaar","school","shelter","plaza"] if k in pairs]
if want:
 w,h=640,360
 canvas=Image.new("RGB",(2*w,86+len(want)*(h+37)),"#161e20");d=ImageDraw.Draw(canvas)
 reg="/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf";bold="/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
 d.text((18,8),"OROM  •  ПАНҶ",font=ImageFont.truetype(bold,25),fill="#f0e6ca")
 d.text((18,46),"Пеш",font=ImageFont.truetype(reg,19),fill="#9ca8a7")
 d.text((w+18,46),"Баъд",font=ImageFont.truetype(reg,19),fill="#adcdb4")
 labels={"bazaar":"Бозори Панҷ","school":"Дарахтон назди мактаб","plaza":"Майдони марказӣ","shelter":"Истгоҳи шаҳрак"}
 for j,key in enumerate(want):
  y=86+j*(h+37)
  for i,folder in enumerate([before,after]):
   im=Image.open(folder/(key+".png")).convert("RGB")
   canvas.paste(im.resize((w,h),Image.Resampling.LANCZOS),(w*i,y))
  d.text((17,y+h+4),labels[key]+"  •  Solo / Android High, 1280×720, Mesa",font=ImageFont.truetype(reg,17),fill="#d0d8d8")
 canvas.save(out/"OROM-Panj-matched.jpg",quality=91,optimize=True)
print([(k,a[k]['draw'],b[k]['draw'],a[k]['primitives'],b[k]['primitives']) for k in pairs])
if "bazaar" in result:print(result["bazaar"]["face_readout"])
