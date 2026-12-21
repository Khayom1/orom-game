import hashlib,json,pathlib,re,sys
from PIL import Image, ImageDraw, ImageFont
import numpy as np
def main(before,after,out):
    before,after,out=map(pathlib.Path,[before,after,out])
    out.mkdir(exist_ok=True,parents=True)
    small=Image.new('RGB',(848,516),'#252923');draw=ImageDraw.Draw(small)
    font=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',14)
    for j,label in enumerate(['Пеш · даромадгоҳи қабулшуда','Баъд · рӯйпӯши девори кӯча']):
        draw.text((7+j*424,4),label,font=font,fill='#eaf1df')
    evidence={}
    for i,name in enumerate(['arrival','street','notice']):
        pair=[Image.open(d/(name+'.png')).convert('RGB') for d in [before,after]]
        a,b=[np.asarray(im,dtype=np.int16) for im in pair];delta=np.abs(a-b).max(2)
        ev={'pixels_different':int(np.count_nonzero(delta)),'pixels_above_4':int(np.count_nonzero(delta>4)),'max_channel':int(delta.max()),'native_size':list(pair[0].size),'sha256':[hashlib.sha256((d/(name+'.png')).read_bytes()).hexdigest() for d in [before,after]]}
        if i<2:
            for j,im in enumerate(pair):
                small.paste(im.resize((416,234),Image.Resampling.LANCZOS),(4+j*424,25+i*245))
            assert ev['pixels_above_4']>250, str((name,ev))
        else:assert ev['max_channel']==0,ev
        evidence[name]=ev
    draw.text((7,498),'Godot 4.6.3  ·  як модел, ду масофа  ·  санҷиши ҷудогона, на акс аз телефон',font=font,fill='#eaf1df')
    small.save(out/'two-distances.webp',quality=88,method=5)
    print(json.dumps(evidence,indent=2))
if __name__=='__main__':main(*sys.argv[1:4])
