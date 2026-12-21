"""Unretouched small matched site fixtures and reproducible silhouette bounds."""
import hashlib,json,pathlib,sys
from PIL import Image,ImageDraw,ImageFont
import numpy as np
def main(D,O):
    D,O=map(pathlib.Path,[D,O]);O.mkdir(exist_ok=True,parents=True)
    stats={};board=Image.new('RGB',(900,620),'#232b2d');draw=ImageDraw.Draw(board)
    font=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',16)
    draw.text((8,4),'Пеш                                      Баъд · аломати мағоза ва дорухона аз роҳи пиёдагард',font=font,fill='#e5eade')
    for kind in ['grocery','pharmacy']:
        for pose in ['street','reverse','entry','distant']:
            name=kind+'-'+pose;pair=[Image.open(D/(kind+'-'+stage+'-'+pose+'.png')).convert('RGB') for stage in ['original','revised']]
            a,b=[np.asarray(im,dtype=np.int16) for im in pair];delta=np.abs(a-b).max(axis=2);m=delta>8;y,x=m.nonzero();bds=[int(x.min()),int(y.min()),int(x.max()),int(y.max())] if len(x) else []
            stats[name]={'visible_changed_by_gt8':int(m.sum()),'delta_bbox':bds, 'native':list(pair[0].size),'sha256':[hashlib.sha256((D/(kind+'-'+s+'-'+pose+'.png')).read_bytes()).hexdigest() for s in ['original','revised']]}
            if pose!='street':continue
            dy=30 if kind=='grocery' else 320
            for j,im in enumerate(pair):
                im=im.resize((440,248),Image.Resampling.LANCZOS);board.paste(im,(j*450+4,dy))
            draw.text((7,dy+250),'Мағозаи хӯрокворӣ' if kind=='grocery' else 'Дорухона',font=font,fill='#e5eade')
    draw.text((8,600),'Танҳо озмоиши ҳар як модели аслӣ дар Godot, на акси телефон.',font=font,fill='#c5d0ca')
    board.save(O/'merchant-frontages.webp',quality=89,method=5)
    print(json.dumps(stats,indent=2))
if __name__=='__main__':main(*sys.argv[1:3])
