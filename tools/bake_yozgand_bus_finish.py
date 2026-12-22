"""Finish the existing, fictional Yozgand bus stop; no new assets at runtime.

Usage: git show d402c697:assets/panj_yozgand/bus/bus.glb > /tmp/old.glb
python tools/bake_yozgand_bus_finish.py /tmp/old.glb assets/panj_yozgand/bus/bus.glb
Tools: Pillow, NumPy and DejaVu Sans (letters rasterised, no bundled font).
"""
from io import BytesIO
from pathlib import Path
import hashlib, json, struct, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont


def rgb(a):
    return Image.fromarray(np.uint8(np.clip(a, 0, 255)))


def paint(im):
    rng = np.random.default_rng(157)
    y, x = np.mgrid[:160, :160]
    def cloud(n=12, size=(160,160)):
        a = np.uint8(rng.uniform(0,255,(n,n)))
        return (np.asarray(Image.fromarray(a).resize(size,Image.Resampling.BICUBIC)).astype(float)-128)/128
    # A single owned sign: physical ratio is 2.60 m to 0.491 m, not square.
    # It has no invented line number, timetable or service operator.
    sign=Image.new('RGB',(960,180),(37,71,65)); g=ImageDraw.Draw(sign)
    g.rounded_rectangle((11,10,948,169),radius=10,outline=(187,195,151),width=4)
    ink=(233,227,195)
    g.rounded_rectangle((40,35,131,133),radius=12,fill=ink)
    g.rounded_rectangle((49,48,122,89),radius=5,fill=(42,75,68))
    g.rectangle((56,132,66,142),fill=ink);g.rectangle((107,132,117,142),fill=ink)
    for cx in [58,113]:g.ellipse((cx-5,111,cx+5,121),fill=(42,75,68))
    g.line((153,29,153,151),fill=(149,167,135),width=4)
    g.text((174,89),'ИСТГОҲ',font=ImageFont.truetype('DejaVuSansCondensed-Bold.ttf',64),fill=(205,214,185),anchor='lm')
    g.text((924,88),'ЁЗҒАНД',font=ImageFont.truetype('DejaVuSansCondensed-Bold.ttf',107),fill=ink,anchor='rm')
    for cx in [23,937]:
        for cy in [22,157]:g.ellipse((cx-3,cy-3,cx+3,cy+3),fill=(141,145,129))
    # Leave colour bleed at the outside of the atlas region.
    region=Image.new('RGB',(320,160),(37,71,65)); region.paste(sign.resize((312,59),Image.Resampling.LANCZOS),(4,50))
    im.paste(region,(320,160))
    # Sun/rain-checked boards: contours follow board length, not its width.
    warp=0.38*np.sin(x/61)+0.65*np.sin(x/29+y/41)+0.5*np.sin(x/35)*np.cos(y/26)
    grain=np.sin(y*2.1+warp*3)+0.45*np.sin(y*.77+warp)
    dry=cloud(8)+.45*cloud(23); rub=np.exp(-((y-80)/59)**2)
    wood=np.array([103.,73.,51.])+((dry*6+grain*4+rub*9)[:,:,None]*[1.0,0.96,.79])
    for side in [10,148]:
        for row in [35,121]:
            rr=((x-side)/1.2)**2+((y-row)/4.)**2
            wood-=np.exp(-rr)[:,:,None]*16
    im.paste(rgb(wood),(160,0))
    # Rear lower sheet is perforated enamel, slightly chalked with a bottom
    # splash band and fasteners; broad enough to survive Android mip selection.
    holes=np.hypot(((x+4*((y//11)%2))%15)-7,((y+1)%11)-5)<1.9
    shade=cloud(6)*4+cloud(17)*2-12*np.exp(-((y-150)/27)**2)
    panel=np.array([77.,100.,97.])+shade[:,:,None]-holes[:,:,None]*22
    for side in [6,153]:
        for row in [8,150]:
            dist=(x-side)**2+(y-row)**2;panel[dist<=4]=[123,128,112];panel[dist<1]=[72,72,63]
    im.paste(rgb(panel),(320,320))
    # Fabricated posts aren't woven cloth. Muted enamel with oxidation
    # concentrated at water traps and lower edges, no painted gold grid.
    chipped=np.clip((cloud(13)+.48*cloud(31)-.37)*2,0,1)*np.exp(-((160-y)/23)**2)
    steel=np.array([64.,90.,83.])+(cloud(9)*4+cloud(21)*2)[:,:,None]+chipped[:,:,None]*[37,-7,-22]
    im.paste(rgb(steel),(320,480))
    # Use the two unused atlas squares for a continuous run of worn poured
    # footway. World metres keep the joints aligned at the two slab ranges.
    # Across the texture: z decreases. Down the texture: x increases.
    V,U=np.mgrid[:320,:160]
    X=-55.97+np.clip((V-4)/312,0,1)*21.96; Z=9.91-np.clip((U-4)/152,0,1)*4.39
    band=np.abs((X+43.76+1.36)%2.72-1.36)
    joint=np.exp(-(band/.062)**2)
    lengthjoint=np.exp(-((Z-7.55)/.039)**2)
    curb=np.exp(-((Z-5.67)/.155)**2)
    small=cloud(21,(160,320)); med=cloud(10,(160,320))
    aggregate=rng.normal(0,1.6,(320,160))
    pad=np.array([132.,128.,115.])+((6*med+4*small+aggregate-26*joint-14*lengthjoint-9*curb)[:,:,None]*[1.,.96,.89])
    im.paste(rgb(pad),(160,320))
    # Original all-site base under those walking slabs; uncoated dry earth
    # and dust rather than another bright flat concrete apron.
    im.paste(rgb(np.array([136.,124.,103.])+(5*cloud(9)+5*cloud(20))[:,:,None]),(0,320))
    return im


def main(src,dst):
    raw=Path(src).read_bytes()
    assert hashlib.sha256(raw).hexdigest()=='b6d3c2d88356c62fda835d748d24f5a07dcb0b52bb72c8532f535754a6987f2f'
    size=struct.unpack_from('<I',raw,12)[0]
    d=json.loads(raw[20:20+size]); b=bytearray(raw[28+size:])
    views=d['bufferViews']
    def arr(i, dt, width):
        v=views[i]
        return np.frombuffer(b,dtype=dt,count=v['byteLength']//np.dtype(dt).itemsize,offset=v['byteOffset']).reshape(-1,width)
    pos=arr(0,'<f4',3); normal=arr(1,'<f4',3); uv=arr(2,'<f4',2); idx=arr(3,'<u2',3)
    tri=pos[idx]; areas=np.linalg.norm(np.cross(tri[:,1]-tri[:,0],tri[:,2]-tri[:,0]),axis=1)/2
    tiles=np.floor(uv[idx].mean(axis=1)*4).astype(int)
    sign=np.unique(idx[(tiles==[2,1]).all(axis=1)])
    assert len(sign)==4
    uv[sign,0]=(324+312*(uv[sign,0]*640-322)/156)/640
    uv[sign,1]=(210+59*(uv[sign,1]*640-162)/156)/640
    slabs=np.unique(idx[(tiles==[0,3]).all(axis=1)&(normal[idx[:,0],1]>.99)&(areas>7)])
    assert len(slabs)==8
    uv[slabs,0]=(164+152*(9.91-pos[slabs,2])/4.39)/640
    uv[slabs,1]=(324+312*(pos[slabs,0]+55.97)/21.96)/640
    imageview=views[d['images'][0]['bufferView']]; off=imageview['byteOffset']
    im=Image.open(BytesIO(bytes(b[off:off+imageview['byteLength']]))).convert('RGB')
    fp=BytesIO();paint(im).save(fp,format='JPEG',quality=82,optimize=True,subsampling=0)
    jpg=fp.getvalue(); imageview['byteLength']=len(jpg)
    payload=bytes(b[:off])+jpg
    d['buffers'][0]['byteLength']=len(payload)
    p=json.dumps(d,separators=(',',':')).encode('utf-8');p+=b' '*(-len(p)%4)
    payload+=b'\0'*(-len(payload)%4)
    a=struct.pack('<I4s',len(p),b'JSON')+p+struct.pack('<I4s',len(payload),b'BIN\0')+payload
    Path(dst).write_bytes(struct.pack('<4sII',b'glTF',2,len(a)+12)+a)

if __name__=='__main__':
    main(*sys.argv[1:])
