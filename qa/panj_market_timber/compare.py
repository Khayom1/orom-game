import hashlib,json
from pathlib import Path
import numpy as np
from PIL import Image,ImageDraw,ImageFont
d=Path(__file__).parent/"proof"
metrics=[json.loads(l.split(" ",1)[1]) for l in (d/"wood-render.log").read_text().splitlines() if l.startswith("MARKET_WOOD ")]
assert len(metrics)==6
m=[[{k:v for k,v in row.items() if k!='phase'} for row in metrics if row['phase']==phase] for phase in ("before","after")]
assert m[0]==m[1]
assert all(r["draw_calls"]==5 and r["resolution"]==[640,360] and r["scale"]==1.0 and r["visible_primitives"]==37527 for r in m[0])
font=ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",17)
board=Image.new("RGB",(1280,774),"#23382e")
brush=ImageDraw.Draw(board)
for k,phase in enumerate(("before","after")):
 for j,cam in enumerate(("shade","aisle")):
  dx,dy=k*640,387*j
  brush.text((dx+8,dy+4),("Рафи нонвойхона" if j==0 else "Роҳрав")+" • "+("Пеш" if k==0 else "Баъд"),font=font,fill="#fff8e9")
  board.paste(Image.open(d/phase/f"{cam}.png").convert("RGB"),(dx,dy+27))
board.save(d/"market-timber-native-ab.webp","WEBP",quality=92,method=4)
rows={}
for cam,box,material in [
 ("shade",(322,12,430,118),"rear boards"),("shade",(68,154,113,194),"loaf stamp"),
 ("shade",(425,143,494,182),"loafs in front"),("aisle",(450,316,621,355),"untouched sunlit pavers"),
 ("fruit-control",(16,175,56,187),"fruit")]:
 a,b=[np.array(Image.open(d/k/f"{cam}.png").convert("RGB").crop(box),dtype=float) for k in ("before","after")]
 px=np.max(np.abs(a-b),axis=2)
 aa,bb=[z @ np.array([.2126,.7152,.0722]) for z in (a,b)]
 rows[material]={"camera":cam,"box":box,"same_rgb":int((px==0).sum()),"pixels":int(px.size),"gt4":int((px>4).sum()),"max_delta":int(px.max()),"median_luma":[float(np.median(aa)),float(np.median(bb))],"p90_luma":[float(np.percentile(aa,90)),float(np.percentile(bb,90))]}
r={"source":json.loads((d/"timber-source.json").read_text()),"captures":m[0],"crops":rows}
(d/"pixel-proof.json").write_text(json.dumps(r,indent=2)+"\n")
print(json.dumps(rows,indent=2))
