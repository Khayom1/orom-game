"""Same-pose Godot capture comparison. Pixels refer to the individual raw frames, not the presentation board."""
import sys,json,re
from pathlib import Path
import numpy as np
from PIL import Image,ImageDraw,ImageFont
A,B,C=map(Path,sys.argv[1:4]);C.mkdir(parents=True,exist_ok=True)
def trace(p):
 return {v['key']:v for line in (p/'trace.log').read_text().splitlines() if line.startswith('SPRINT_VIEW ') and (v:=json.loads(line.split(' ',1)[1]))}
aa,bb=trace(A),trace(B);ks=['greens-approach','greens-close','bread'];rows=[]
for k in ks:
 a,b=aa[k],bb[k];assert all(a[f]==b[f] for f in ('pose','fov','quality','scale','pixels','renderer','gpu','msaa')) and a['scale']==1.,k
 pa=np.array(Image.open(A/(k+'.png')).convert('RGB'));pb=np.array(Image.open(B/(k+'.png')).convert('RGB'));df=abs(pa.astype(int)-pb).max(2)
 rows.append({'key':k,'native':a['pixels'],'eye_transform':a['pose'],'FOV':a['fov'],'render':a['renderer'],'adapter':a['gpu'],'scale':a['scale'],'draws':[a['draw'],b['draw']],'submitted_primitives':[a['primitives'],b['primitives']],'rgb_changed_gt_8_raw':int((df>8).sum())})
(C/'stock.json').write_text(json.dumps(rows,indent=2)+'\n')
font='/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf';bold='/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'
w=586;h=330;board=Image.new('RGB',(w*2+38,3*(h+34)+104),(24,28,26));d=ImageDraw.Draw(board)
d.text((13,6),'OROM  ·  Бозори Панҷ',font=ImageFont.truetype(bold,28),fill=(245,234,205))
d.text((13,49),'Пеш',font=ImageFont.truetype(font,20),fill=(202,198,182))
d.text((w+25,49),'Баъд',font=ImageFont.truetype(font,20),fill=(187,212,177))
for j,(k,l) in enumerate(zip(ks,['Аз роҳи даромад','Пиёзи кабуд, шалғамча ва кабудӣ','Нони гарм ва кулча'])):
 y=78+j*(h+34);d.text((13,y),l,font=ImageFont.truetype(font,17),fill=(216,216,195))
 for i,p in enumerate([A,B]):
  im=Image.open(p/(k+'.png')).convert('RGB').resize((w,h),Image.Resampling.LANCZOS)
  board.paste(im,(13+i*(w+12),y+24))
board.save(C/'panj-market-stock.webp',quality=85,method=6)
print([(r['key'],r['draws'],r['submitted_primitives']) for r in rows])
