"""Original daylight enamel-panel artwork. Text comes from panj-quarter.json."""
from PIL import Image,ImageDraw,ImageFont
from pathlib import Path
F=Path('/usr/share/fonts/truetype/dejavu')
root=Path(__file__).resolve().parents[3];s=2
im=Image.new('RGB',(512*s,512*s),'#344c56');d=ImageDraw.Draw(im)
def f(n,file='DejaVuSansCondensed-Bold.ttf'):
    return ImageFont.truetype(str(F/file),n*s)
for i,name in enumerate(['Акбар Шарифи','Саъди Шерози','Садриддин Айнӣ','Айнӣ']):
    y=i*128
    d.rectangle((0,y*s,512*s,(y+128)*s),fill='#bfc5ad')
    d.rounded_rectangle((2*s,(y+2)*s,509*s,(y+125)*s),radius=9*s,fill='#214a54',outline='#718b84',width=2*s)
    d.rounded_rectangle((8*s,(y+8)*s,503*s,(y+119)*s),radius=6*s,outline='#e3dfc5',width=2*s)
    d.text((256*s,(y+32)*s),'К Ӯ Ч А И',font=f(19),fill='#c4d2c3',anchor='mm')
    d.line((87*s,(y+35)*s,181*s,(y+35)*s),fill='#babb9e',width=2*s)
    d.line((331*s,(y+35)*s,424*s,(y+35)*s),fill='#babb9e',width=2*s)
    font=f(51)
    while d.textlength(name.upper(),font=font)>448*s:font=f(font.size//s-1)
    d.text((256*s,(y+79)*s),name.upper(),font=font,fill='#f4efd1',anchor='mm',stroke_width=0)
    for x in [19,493]:
        for h in [20,108]:
            d.ellipse(((x-3)*s,(y+h-3)*s,(x+3)*s,(y+h+3)*s),fill='#91a197')
            d.line(((x-1.2)*s,(y+h+1)*s,(x+1.2)*s,(y+h-1)*s),fill='#3b524d',width=s)
im.resize((512,512),Image.Resampling.LANCZOS).save(root/'game/yozgand/street_enamel.webp',lossless=True,method=6)
