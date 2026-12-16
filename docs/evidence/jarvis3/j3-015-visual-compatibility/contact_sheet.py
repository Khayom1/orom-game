from PIL import Image,ImageDraw
import sys
from pathlib import Path
order='house farm plants rocks ground animals day night fog ambient_fallback'.split()
d=Path(sys.argv[1]); out=Image.new('RGB',(1020, 5*344),(24,31,33)); pen=ImageDraw.Draw(out)
for i,k in enumerate(order):
 a=Image.open(d/(k+'.png')).convert('RGB')
 if a.size!=(510,320) or max(hi-lo for lo,hi in a.getextrema())<28: raise ValueError(k)
 x,y=i%2*510,i//2*344
 out.paste(a,(x,y+24)); pen.text((x+10,y+5),k.replace('_',' ').upper(),fill=(247,238,220))
out.save(sys.argv[2],quality=82,optimize=True)
