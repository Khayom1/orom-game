"""Fictional retail graphic, baked material, and sign atlas. Pure procedural source, no brands."""
from math import sin, pi, cos
from random import Random
import numpy as np
from PIL import Image,ImageDraw
from finish import title,tint,edge

def design(A,N,M,R,medical):
    rng=np.random.default_rng(11353+medical)
    rand=Random(1501+medical)
    heights=np.zeros((1024,1024),np.float32)
    mask=np.zeros_like(heights)
    Rough=np.asarray(M.resize((1024,1024),Image.Resampling.BICUBIC)).copy()
    brand='285249' if medical else '67422d'
    card='edf0de' if medical else 'fae7c6'
    def region(key,w,h,x,y,pad=2):
        R[key]=((x+pad)/1024,(y+pad)/1024,(x+w-pad)/1024,(y+h-pad)/1024)
    def put(k,img,x,y,hgt=None,m=.0,rough=.83,pad=2):
        A.paste(img,(x,y))
        w,h=img.size
        region(k,w,h,x,y,pad)
        if hgt is not None:heights[y:y+h,x:x+w]=hgt;mask[y:y+h,x:x+w]=1.
        Rough[y:y+h,x:x+w,0]=249
        Rough[y:y+h,x:x+w,1]=round(rough*255)
        Rough[y:y+h,x:x+w,2]=round(m*255)
    def noise(w,h,m,n):
        ar=rng.normal(size=(n,m)).astype('f4')
        return np.asarray(Image.fromarray(ar).resize((w,h),Image.Resampling.BICUBIC))
    def mix(img,n):
        return Image.fromarray(np.uint8(np.clip(np.asarray(img,dtype='f4')+n[:,:,None],0,255)))
    def solid(w,h,col):
        return Image.new('RGB',(w,h),tint(col))
    def grain(w,h,s=1):
        return (noise(w,h,27,24)*1.32+noise(w,h,7,5)*2.36+noise(w,h,w,h)*1.67)*s
    def symbol(d,s,x,y,c,q=1):
        a=tint(c); U=lambda n:n*q
        P=lambda xy:(x+U(xy[0]),y+U(xy[1]))
        def line(Pts,w):d.line(tuple(P(i) for i in Pts),fill=a,width=max(1,round(U(w))))
        def poly(Pts):d.polygon(tuple(P(i) for i in Pts),fill=a)
        def ellipse(b,w=0):
            d.ellipse((x+U(b[0]),y+U(b[1]),x+U(b[2]),y+U(b[3])),outline=a,fill=a if not w else None,width=max(1,round(U(w))))
        if s=='wheat':
            line([(0,14),(0,-14)],2)
            for i in [0,1,2]:
                h=-8+i*9
                for v in [-1,1]:poly([(0,h+5),(v*7,h),(v*11,h-6),(v*1,h-2)])
        elif s=='fruit':
            ellipse((-13,-8,5,13)); ellipse((-3,-9,15,11)); line([(2,-6),(5,-15),(9,-18)],2)
            poly([(8,-13),(13,-17),(17,-16),(14,-11)])
        elif s=='leaf':
            poly([(-15,9),(-9,-2),(1,-10),(14,-15),(14,-7),(9,4),(0,12),(-9,13)])
            line([(-17,13),(-16,16),(-1,7)],2)
        elif s=='water':
            poly([(0,-16),(-9,-3),(-13,4),(-8,12),(0,16),(8,12),(11,6),(10,-1)])
        elif s=='comb':
            for xx,yy in [(-8,-5),(3,-5),(-3,6),(8,6)]:
                poly([(xx+5*cos(pi*j/3),yy+5*sin(pi*j/3)) for j in range(6)])
        elif s=='shield':
            poly([(-11,-10),(0,-14),(11,-10),(11,3),(8,9),(0,14),(-8,10),(-11,4)])
        elif s=='drops':
            for xx,yy,t in [(-7,1,0),(5,-4,-1),(9,7,3)]:poly([(xx,yy-9+t),(xx-5,yy),(xx-5,yy+5),(xx,yy+7),(xx+5,yy+5),(xx+5,yy)])
        elif s=='roll':
            ellipse((-12,-11,9,11),2);ellipse((-8,-7,4,7),2);line([(5,-10),(15,-4),(16,12),(5,12)],3)
        elif s=='wrap':
            line([(-11,-9),(6,-9),(12,-2),(11,7),(-4,10),(-11,3),(-11,-9)],3)
            for h in [-3,1,5]:line([(-5,h),(6,h)],1)
        else:
            ellipse((-14,-12,13,12));ellipse((-8,-7,7,7),2)
    if medical:
        upper=[
          ('ДОКА','Печонидашуда','366f67','edeee0','wrap'),
          ('БАНД','Нарм','53748a','e1e8e2','wrap'),
          ('ПАХТА','Тоза','8f8267','f6efe0','roll'),
          ('ПӮСТ','Нигоҳубин','a77965','f0e5df','drops'),
          ('МАТОЪ','Печон','6c747b','e6e7e2','roll'),
          ('ЁРӢ','Лавозимот','63786a','e7eee0','shield'),
          ('ОБ','Тоза','5a7985','e8eee9','water'),
          ('САЛОМ','Рӯзмарра','518c7f','e2eee7','leaf'),
          ('ПАНОҲ','Қуттӣ','b78b6c','f4e9d9','shield'),
          ('БЕҲДОШТ','Гигиена','797e80','e2e3e0','drops'),
          ('ДАСТ','Тозагӣ','648866','e1e9d8','leaf'),
          ('БОҒ','Нарм','687576','e7ebe2','leaf'),
          ('СОБӮН','Бе бӯй','8c777f','ece6e7','drops'),
          ('БАСТА','Хушк','977c64','eee4d4','wrap'),
          ('НАХ','Пахта','7b867d','efeee6','roll'),
          ('ҲИМОЯ','Маҷмӯа','456b68','e5ece4','shield')]
    else:
        upper=[
          ('ОРД','Орди гандум','815b39','e9d4af','wheat'),
          ('ЧОЙ','Кӯҳӣ','515c42','e1dfac','leaf'),
          ('БИРИНҶ','Сафед','6f4e36','e8dbb8','wheat'),
          ('СЕБ','Хушк','68493f','ddc69d','fruit'),
          ('ОБ','Чашма','3e6972','d1e3d8','water'),
          ('ҶАВ','Дона','94744d','ead5ab','wheat'),
          ('АСАЛ','Кӯҳсор','ad7038','f3deaa','comb'),
          ('МУРАББО','Мевагӣ','713b45','ead0b2','fruit'),
          ('ЧОЙ','Боғистон','6c5153','e4d3ae','leaf'),
          ('ЗИРА','Хушбӯй','765744','ded0b6','leaf'),
          ('ШИР','Рӯзмарра','637b79','e4e8d2','drops'),
          ('ШАКАР','Майда','9a6e4d','f2dcbb','wheat'),
          ('НАМАК','Кӯҳӣ','5a6774','e1e2c9','water'),
          ('РАВҒАН','Зард','79935c','d9d8a5','drops'),
          ('БОДОМ','Боғ','9c6346','e9d0a9','fruit'),
          ('НОН','Гандумӣ','92734d','e7c99d','wheat')]
    for i,(text,subtitle,ink,pale,ico) in enumerate(upper):
        shape=i%5
        im=solid(64,160,pale);d=ImageDraw.Draw(im)
        if shape==0:
            d.rectangle((2,2,61,157),outline=tint(ink),width=2)
            d.rectangle((5,7,58,32),fill=tint(ink))
            title(d,32,20,48,12,text,card,not medical)
            symbol(d,ico,32,72,ink,1.25)
            title(d,32,101,47,11,subtitle,ink)
            d.rectangle((8,123,56,153),outline=tint(ink))
        if shape==1:
            d.polygon([(0,0),(63,0),(63,38),(0,84)],fill=tint(ink))
            title(d,30,23,52,15,text,card)
            symbol(d,ico,36,83,ink)
            title(d,32,121,48,10,subtitle,ink)
        if shape==2:
            d.rectangle((2,2,19,157),fill=tint(ink))
            for h in (14,115,147):edge(d,(21,h,59,h),ink,2)
            symbol(d,ico,40,63,ink,1.06)
            for j in range(8):edge(d,(7,105+j*4,15,105+j*4),card)
            title(d,42,91,39,10,text,ink,not medical)
        if shape==3:
            d.rectangle((5,106,58,151),fill=tint(ink))
            d.ellipse((12,32,54,76),outline=tint(ink),width=3)
            symbol(d,ico,33,53,ink,.84)
            title(d,33,91,52,13,text,ink)
            title(d,32,129,44,9,subtitle,card)
        if shape==4:
            d.rounded_rectangle((3,4,61,154),radius=5,outline=tint(ink),width=2)
            title(d,32,30,54,13,text,ink,not medical)
            d.rounded_rectangle((8,51,54,111),radius=12,fill=tint(ink))
            symbol(d,ico,30,80,pale,1.06)
            title(d,33,131,49,10,subtitle,ink)
        y0=139 if shape!=4 else 146
        start=36 if shape==2 else 9
        for j in range(19):
            if rand.randrange(3):edge(d,(start+j,y0,start+j,y0+(8 if shape!=4 else 5)),ink)
        H=grain(64,160,.72)
        Ht=.012*noise(64,160,33,90)+.021*np.sin(np.arange(160)[:,None]*.17)+.003*H
        put('pack'+str(i),mix(im,H),i*64,552,Ht,rough=(.80 if shape in [0,4] else .62))
    for k in range(4):
        region('goods'+str(k),256,160,k*256,552,4)
    groups=[
        (['ДОРУҲО','НИГОҲУБИН','ЁРИИ АВВАЛ','ХАЗИНА','КАБИНЕТ'] if medical else
         ['ХӮРОКВОРӢ','НОНИ ТАРУ ТОЗА','ЧОЙ ВА ҒАЛЛА','ХАЗИНА','ТАНӮР']),
    ][0]
    # Physical panel aspect ratios, independent raster dimensions, compact two-row atlas space.
    # Fonts and borders share no color bleed between adjacent signs after mipmapping.
    A.paste(tint(brand),(0,184,1024,296))
    rects=[(0,184,456,56),(460,184,416,56),(0,240,416,56),(420,240,170,56),(594,240,220,56)] if not medical else [
        (0,184,300,56),(304,184,408,56),(0,240,392,56),(396,240,169,56),(569,240,217,56)]
    for i,txt in enumerate(groups):
        X,Y,ww,h=rects[i]
        col='4c3627' if not medical else '254c42'
        if i in (0,3):
            im=solid(ww,h,col); d=ImageDraw.Draw(im)
            outline='cba477' if not medical else 'c6d3b9'
            textcol='fff1d3' if not medical else 'f3f3e3'
        else:
            im=solid(ww,h,'eddac1' if not medical else 'ebebdb'); d=ImageDraw.Draw(im)
            outline='87674a' if not medical else col
            textcol='4e3526' if not medical else col
        d.rounded_rectangle((3,3,ww-4,h-4),radius=4,outline=tint(outline),width=2)
        hint=25 if i in (0,1,2) else 27
        title(d,ww/2,h/2,ww-41,hint,txt,textcol,not medical and (i==0 or i==4))
        if ww>300:
            for x in (13,ww-14):
                d.polygon([(x-4,h/2),(x,h/2-4),(x+4,h/2),(x,h/2+4)],fill=tint(outline))
        put('mark'+str(i),im,X,Y,None,.045,.51,pad=3)
    # The untouched far shell also uses the same material colors, just lower mip count.
    R['back']=R['mark0'];R['till']=R['mark3'];R['side']=R['mark1'];R['side2']=R['mark2']
    ww=318
    sign=solid(ww,112,card);d=ImageDraw.Draw(sign)
    d.rounded_rectangle((3,5,ww-5,107),radius=5,outline=tint(brand),width=3)
    title(d,ww/2,33,278,26,'ВАҚТИ КОР',brand)
    edge(d,(36,51,282,51),brand,2)
    title(d,ww/2,79,278,27,'08:00 – 20:00',brand)
    put('hours',sign,0,912,None,.02,.63)
    sign=solid(192,112,brand);d=ImageDraw.Draw(sign)
    d.rounded_rectangle((5,5,185,105),radius=5,outline=tint(card),width=2)
    title(d,96,55,164,31,'КУШОДА',card)
    put('open',sign,318,912,None,.02,.64)
    w,h=194,112
    board=solid(w,h,'b6c0ac');d=ImageDraw.Draw(board)
    H=np.zeros((h,w),'f')
    for j in range(4,h,7):
        for i in range(3,w,7):
            d.ellipse((i-1,j-1,i+1,j+1),fill=(83,98,79))
            d.point((i,j+2),fill=(218,221,190))
            H[j-1:j+2,i-1:i+2]=-.095
    put('peg',mix(board,grain(w,h)),510,912,H,.15,.77)
    w,h=190,112
    img=solid(w,h,'d1a469');d=ImageDraw.Draw(img)
    for i in range(1900):
        x=rand.randrange(w);y=rand.randrange(h);cx=rand.randrange(0,4)
        d.ellipse((x-cx,y-cx/2,x+cx,y+cx/2),fill=tint(rand.choice(['a36736','dfad6c','e9bf80','c28a46','e2ae73','e9cb8e','a46936'])))
    for ii in range(13):
        j=9+7*ii
        d.arc((9,j-8,179,j+21),191,350,fill=tint('f3d38e'),width=2)
    H=.045*noise(w,h,42,44)+.014*noise(w,h,84,78)
    put('bread',img,704,912,H,.0,.87)
    for i,c in enumerate(['c78664','ce9d47','8a9c54','bc8c52']):
        w,h=25,112
        im=solid(w,h,c);d=ImageDraw.Draw(im)
        for k in range(246):
            x=rand.randrange(w);y=rand.randrange(h);vl=rand.randrange(-29,23);cl=tint(c)
            d.point((x,y),fill=tuple(max(0,min(255,v+vl)) for v in cl))
        put('produce'+str(i),im,894+i*25,912,.036*noise(w,h,w,h),.01,.57,pad=3)
    put('solid',solid(30,112,'ffffff'),994,912,None,0,.76,9)
    w,h=128,100
    weave=(np.sin(np.arange(w)[None,:]*pi*.61)+.81*np.sin(np.arange(h)[:,None]*pi*.61))
    stagger=np.cos(np.arange(w)[None,:]*pi*.339)*(1.-np.sin(np.arange(h)[:,None]*pi*.302))
    put('sack',mix(solid(w,h,'ba9e75'),5.5*weave+3.1*stagger+grain(w,h)),768,812,
        .023*weave+.016*stagger,.0,.89)
    img=solid(128,100,'b88c4d');d=ImageDraw.Draw(img)
    for i in range(640):
        x=rand.randrange(128);y=rand.randrange(100)
        w=rand.randrange(1,5);h=rand.randrange(1,3)
        d.ellipse((x-w,y-h,x+w,y+h),fill=tint(rand.choice(['aa7a3f','cca467','dcb170','b58f56','8d6336','cfaa79'])))
    put('kernels',img,896,812,.049*noise(128,100,89,73),.0,.96)
    w,h=256,100
    x,y=np.arange(w)[None,:],np.arange(h)[:,None]
    web=.45*np.sin(x*pi*.21)+.52*np.cos(y*pi*.42)*np.sin(x*pi*.105)
    band=np.sin(x*pi*.25+np.sin(y*pi*.51))
    put('wicker',mix(solid(w,h,'b58c56'),15*web+4*band+grain(w,h)),768,712,.075*web+.032*band,.01,.82)
    w,h=128,99
    put('plate',mix(solid(w,h,'d9ddd0'),grain(w,h,.40)),512,812,.010*noise(w,h,34,61),.09,.47)
    put('paper',mix(solid(w,h,'e0ceb0'),grain(w,h,.72)),640,812,.015*noise(w,h,35,69),.01,.86)
    w,h=256,100
    brushed=.65*noise(w,h,9,72)+.25*noise(w,h,35,h)
    put('steel',mix(solid(w,h,'adab9b'),3.2*brushed+grain(w,h,.39)),512,712,.027*brushed,.66,.42)
    R['medical_notice']=R['mark2'];R['milk_case']=R['mark4'];R['bakes']=R['steel'];R['metal']=R['steel']
    # Align the embossed enamel with visible title lettering, no second mesh pass.
    sign=np.asarray(A.crop((0,0,1024,184)),dtype='f4')/255
    pig=.28*sign[:,:,0]+.54*sign[:,:,1]+.18*sign[:,:,2]
    e=np.clip((pig-.57)*5.,0,1)
    heights[:184]=.154*e+.0036*noise(1024,184,83,31)
    mask[:184]=1.
    Rough[:184,:,1]=np.uint8(152-53*e)
    Rough[:184,:,2]=np.uint8((.11 if medical else .38)*e*255)
    ht=np.asarray(Image.fromarray(heights).resize((512,512),Image.Resampling.BILINEAR))
    m0=np.asarray(Image.fromarray(mask).resize((512,512),Image.Resampling.BILINEAR))
    m=m0>.55
    dx=(np.roll(ht,-1,axis=1)-np.roll(ht,1,axis=1))*.92
    dy=(np.roll(ht,-1,axis=0)-np.roll(ht,1,axis=0))*.92
    f=1./np.sqrt(dx*dx+dy*dy+1.)
    a=np.uint8(np.clip(np.stack([-dx*f,-dy*f,f],axis=2)*127.0+128,0,255))
    n=np.asarray(N).copy()
    n[m]=a[m]
    return A,Image.fromarray(n),Image.fromarray(Rough).resize((256,256),Image.Resampling.LANCZOS)
