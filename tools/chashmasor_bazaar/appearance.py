"""Baked material variation for the market. No raster assets are sourced."""
from pathlib import Path
from math import pi, cos, sin, sqrt
import io, random
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

SIZE = 2048
def veg_slot(i):
    x=1024 + (i%4)*128
    y=1536 + (i//4)*128
    return x+5,y+5,x+123,y+123

def goods_slot(i):
    x=1536 + (i%4)*128
    y=1536 + (i//4)*128
    return x+5,y+5,x+123,y+123

def objects_slot(i):
    x=1024 + i*128
    return x+5,1800,x+123,1910

def tile_noise(rng,w,h,a,b):
    r=rng.normal(size=(b,a)).astype('f')
    zz=np.concatenate([r,r[:,:1]],axis=1)
    zz=np.concatenate([zz,zz[:1,:]],axis=0)
    return np.asarray(Image.fromarray(zz).resize((w+w//a,h+h//b),Image.Resampling.BICUBIC).crop((0,0,w,h)))

def g(t,w):
    return np.exp(-((t/w)**2))

def uv_split(box, u0,v0,u1,v1):
    x,y,r,b=box
    return x+(r-x)*u0,y+(b-y)*v0,x+(r-x)*u1,y+(b-y)*v1

def art(original,font_path):
    rng=np.random.default_rng(62811)
    im=original.convert("RGB")
    orig=np.array(im).astype('f')
    height=np.zeros((SIZE,SIZE),dtype='f')
    rough=np.full((SIZE,SIZE),.83,dtype='f')
    def rs(n,m,p,q):
        return tile_noise(rng,n,m,p,q)
    def tone(r,data,rr=None,hh=None):
        x,y,w,h=r
        orig[y:y+h,x:x+w]=np.clip(data,1,255)
        if rr is not None:rough[y:y+h,x:x+w]=rr
        if hh is not None:height[y:y+h,x:x+w]=hh
    def patch(x,y,w,h):
        return orig[y:y+h,x:x+w].copy()

    # Slightly chipped paver edges, microcement in the grout, a walked silver
    # centerline and reddish weather staining at the market's rain lines.
    w,h=1024,768
    y,x=np.mgrid[:h,:w];u=np.abs((x-512)/46.18);v=np.abs((y-384)/47)
    row=y//15
    wy=y%15; wx=(x-row%2*15+1)%30
    warp=rs(w,h,52,40)*.36 + rs(w,h,190,132)*.22
    chip=np.maximum(0,rs(w,h,238,188)-1.16)*2.30
    heightfield=np.clip(np.minimum(np.minimum(wx,30-wx),np.minimum(wy,15-wy))+warp-chip,0,2.7)/2.7
    central=g(np.minimum(u,v),1.12)*.44
    drip=g(v-6.52,.35)+g(u-9.01,.38)
    natural=rs(w,h,160,120)*2.0+rs(w,h,17,14)*2.3
    col=patch(0,0,w,h)
    col*= (0.87+heightfield*.112)[:,:,None]
    col+=np.array([3.7,5.0,6.0])*central[:,:,None]
    col+=np.array([-5.,-10.,-12.])*drip[:,:,None]
    col+=natural[:,:,None]
    tone((0,0,w,h),col,.74+.17*(1-heightfield)-.11*central+.01*natural,
         1.30*heightfield+.034*natural)

    # Timber cross-sections vary continuously; black resin in the grain and
    # darker knot rings following oval flow, with creamy wear at plank edges.
    w,h=1024,256
    y,x=np.mgrid[:h,:w]
    z=np.zeros((h,w),dtype='f')
    for xc,yc,a,b in [(245,64,49,11),(647,173,66,8),(806,105,48,13),(446,227,35,8)]:
        dd=((x-xc)/a)**2+((y-yc)/b)**2
        z+=np.exp(-.27*dd)*np.cos(13.3*np.sqrt(.013+dd))
    wavy=y+(rs(w,h,6,7)*3.2+rs(w,h,12,90)*.83)*(1+z*.42)
    grain=np.sin(wavy*1.69)+.39*np.sin(wavy*2.68+.45)
    flakes=np.clip(rs(w,h,47,220)-1.22,0,3)*7
    aux=rs(w,h,24,68)*4.3+rs(w,h,4,63)*9.1
    shade=210+grain*9+z*6+aux-flakes - 23*g(y-5,10) - 24*g(y-(h-5),11)
    timber=np.stack([shade*1.018,shade*.987,shade*.933],axis=2)
    tone((1024,0,w,h),timber,.76+.093*z+.008*grain,.110*grain+.16*z+.031*aux)

    # Curved ceramic pans, matte old clay, tiny chips and recognisable overlap.
    y,x=np.mgrid[:256,:1024]; vv=(y%31)/31; uu=(x%22)/22
    warp=.026*rs(1024,256,28,22)
    broad=rs(1024,256,31,29)
    fine=rs(1024,256,200,68)
    roll=10.0*np.cos((uu-warp)*pi*2.0)
    mud=g(vv-.88,.16)
    sharp=g(vv-.96,.052)
    clay=206+roll+broad*5+fine*1.9+9*g(vv-.77,.046)-35*sharp
    tone((1024,256,w,h),np.stack([clay*(1.013-.018*mud),clay*(1.004-.022*mud),clay*.979],axis=2),
         .76+.099*mud+.047*broad,.14*roll-.27*sharp+.035*fine)

    # Fired glaze trims, worn center of the enamel, matte cloth and itikat.
    for label,(x,y,w,h) in [
        ("trim",(0,768,1024,256)),("sign",(1024,512,1024,248)),
        ("small signs",(1024,760,1024,392)),("woven",(0,1024,1024,1024)),
        ("canvas",(1024,1152,1024,384))]:
        n=rs(w,h,33,18); micro=rs(w,h,w//7,h//5)
        col=patch(x,y,w,h)
        if label in ("sign","small signs","trim"):
            chips=np.clip(rs(w,h,w//6,h//4)-1.77,0,1.3)*15
            zz=np.linspace(.13,-.13,h)[:,None]
            tone((x,y,w,h),col*(1+.027*n+zz*.32)[:,:,None]+(chips+1.4*micro)[:,:,None],
                  .56+.06*n+chips*.006,.046*micro+.07*chips)
        else:
            yy,xx=np.mgrid[:h,:w]
            d=np.sin(xx*1.51)*np.cos(yy*1.45)
            abs_lum=np.mean(col,axis=2)/255
            scatter=rs(w,h,51,86)
            blend=.966+.048*n+.018*scatter+.030*d
            tone((x,y,w,h),col*blend[:,:,None]+ np.array([6.,5.,4.])*np.maximum(0,micro[:,:,None]-.10),
                  .89+.064*n+.025*abs_lum,.061*d+.095*n)

    # Remap original tray textures to half-size wells with extrusion guards.
    # The freed islands are used for close modeled goods, endgrain and labels.
    tiles=[]
    for i in range(7):
        sx=1024+(i%4)*256
        sy=1536+(i//4)*256
        q=im.crop((sx+8,sy+8,sx+248,sy+248)).resize((118,118),Image.Resampling.LANCZOS)
        tiles.append(np.pad(np.array(q),((5,5),(5,5),(0,0)),mode='edge'))
    orig[1536:1792,1024:]=np.array([132,98,64],dtype='f')
    for i,d in enumerate(tiles):
        x,y,_,_=veg_slot(i)
        shade=rs(128,128,19,17)*2.
        tone((x-5,y-5,128,128),d.astype('f')*.91+shade[:,:,None],.75+.019*shade,.05*shade)

    # Eight profile atlases. UVs run around the skin, then along the base to
    # the crown; all seams in the directional noise tile continuously.
    fruit_colors=[
        ((115,33,27),(175,67,37)), ((179,97,31),(222,154,58)),
        ((107,132,34),(184,178,60)), ((92,49,24),(141,90,42)),
        ((162,120,74),(224,178,110)), ((53,88,34),(120,148,51)),
        ((165,114,38),(218,166,81)), ((139,85,27),(226,172,83))]
    y,x=np.mgrid[:128,:128];u=x/127.;v=y/127.
    for i,(c0,c1) in enumerate(fruit_colors):
        ox,oy,_,_=goods_slot(i)
        coarse=rs(128,128,11,9)
        fine=rs(128,128,50,49)
        pore=np.maximum(0,rs(128,128,37,55)-1.05)**1.17
        seed=np.sin((x+.3*coarse)*.91)*np.cos((y+.2*fine)*.91)
        streak=g(np.sin(u*pi*11+.34*coarse+.23*np.sin(v*12)),.27)
        if i in (3,4,6,7):     # walnut, dried apricot and baked goods
            s=.50+.23*coarse+.11*fine-.16*pore
            relief=.14*coarse+.042*fine-.043*pore
            roughness=.79+.047*fine
            if i==3:s-=streak*.17; relief-=streak*.32
        elif i == 5:            # watermelon skin: freckles, longitudinal veins
            s=.51+.16*coarse+.11*fine-.34*streak
            relief=.032*fine+.094*streak
            roughness=.54+.029*fine+.041*pore
        else:
            s=.62+.16*coarse+.075*fine-.32*g(v-.027,.104)-.080*pore
            relief=.039*fine-.055*pore
            roughness=.53+.067*fine+.032*pore
        if i==7:
            radiance=np.maximum(0,(seed-.72)*3.6)
            pattern=np.cos((u*2*pi)*12.+3.3*np.sin(v*7))
            s+=.13*radiance-.14*g(v-.38,.034)*pattern-.27*g(v-.50,.114)
            relief+=.15*radiance-.12*g(v-.38,.034)*pattern
        co=np.array(c0)+np.clip(s,0,1)[:,:,None]*(np.array(c1)-np.array(c0))
        tone((ox-5,oy-5,128,128),co,roughness,relief)

    # Rolled steel patina; clay slips; sawn end grain; leaf/sack fibres.
    xx,yy=np.meshgrid(np.linspace(-1,1,128),np.linspace(-1,1,120))
    for i in range(6):
        x,_,_,_=objects_slot(i)
        fine=rs(128,120,43,49);medium=rs(128,120,18,15)
        if i == 0:  # glazed clay with cream slip rim
            s=.53+.17*medium+.034*fine
            high=np.exp(-((yy+.68)/.082)**2)+.76*np.exp(-((yy-.50)/.062)**2)
            c=np.stack([160+48*s+28*high,160+59*s+26*high,147+57*s+26*high],axis=2)
            rr=.45+.14*high+.036*fine
            relief=.15*high+.063*fine
        elif i == 1:  # engraved enamel scale
            v=207+7*medium+2*fine-39*abs(yy)**8
            c=np.stack([v*.988,v*1.005,v*.995],axis=2)
            rr=.40+.095*medium
            relief=.02*fine
        elif i == 2:  # end grain
            rings=np.cos(np.sqrt((xx+.32)**2+.76*(yy+.11)**2)*44.+1.1*medium)
            v=179+21*rings+9*medium+5*fine
            c=np.stack([v*1.16,v*1.002,v*.836],axis=2)
            rr=.79+.059*medium
            relief=.19*rings+.042*fine
        elif i == 3:  # straw sack
            rid=np.sin(xx*109.0+medium*.37)*np.sin(yy*103.0)
            v=171+16*rid+10*medium+2.3*fine
            c=np.stack([v*1.21,v*1.04,v*.84],axis=2)
            rr=.91+.036*fine
            relief=.12*rid+.07*fine
        elif i == 4:  # rye colour and agate slip roots
            r=np.sqrt(xx*xx+yy*yy)
            rim=g(r-.73,.077)
            v=179+15*medium+9.3*fine-30*rim-32*g(r,.39)
            c=np.stack([v*1.31,v*1.04,v*.74],axis=2)
            rr=.73+.052*fine
            relief=.11*medium-.092*rim
        else:
            # Edible face of a cut pomegranate: aril clusters and the pale pith.
            rr_=np.sqrt(xx**2+yy**2)
            theta=np.arctan2(yy,xx)
            div=g(np.cos(4*theta+.68*np.sin(rr_*9)),.125)
            seed1=np.cos(40*xx+2.08*np.sin(yy*38.+medium*.18))
            seed2=np.sin(38*yy+.61*np.cos(xx*42))
            cells=np.clip(.32+.205*seed1+.26*seed2+.17*medium,0,1)
            col=np.array([124.,17.,23.])+cells[:,:,None]*np.array([81.,36.,21.])
            pith=np.clip(.24*div+.84*g(rr_-.87,.082)+.42*g(rr_,.16),0,1)
            c=col*(1-pith[:,:,None])+np.array([221.,179.,115.])*pith[:,:,None]
            rr=.49+.097*fine+.15*pith
            relief=.14*cells-.16*pith
        tone((x-5,1795,128,120),c,rr,relief)

    # Original fictional enamel notices in unused atlas island.
    labels=[('МАҲАЛЛӢ','МАҲСУЛОТИ','235550'),('ДАСТӢ','ҲУНАРИ','704f42')]
    marks=Image.fromarray(np.clip(orig,0,255).astype('u1'))
    P=ImageDraw.Draw(marks)
    font=ImageFont.truetype(str(font_path),18)
    for k,(a,b,bg) in enumerate(labels):
        x=1024+k*192
        y=1920
        P.rounded_rectangle((x+3,y+2,x+184,y+90),radius=6,fill='#'+bg,outline='#ddb47c',width=4)
        P.text((x+94,y+33),b,anchor='mm',fill='#e9d5ae',font=font)
        P.text((x+94,y+59),a,anchor='mm',fill='#fff0d6',font=font)
        for j in (-1,1):
            P.ellipse((x+91+78*j-3,y+44,x+91+78*j+3,y+49),fill='#ac885c')
        orig[y:y+93,x:x+190]=np.array(marks)[y:y+93,x:x+190]
        rough[y:y+93,x:x+190]=.58
    # Preserve neutral white/tiny solid parts, preserve hand painted labels.
    orig[1960:,1900:]=255
    height[1950:,1890:]=0
    rough[1950:,1890:]=.73
    # One integrated normal/rough sheet. Constant-UV parts use neutral texels.
    dy,dx=np.gradient(height)
    nx=-dx*.61; ny=dy*.61
    n=np.stack([nx,ny,np.ones_like(nx)],axis=2)
    n/=np.linalg.norm(n,axis=2,keepdims=True)
    normal=np.clip(np.rint(n*127.5+127.5),0,255).astype('u1')
    rr=np.clip(np.rint(rough*255),13,255).astype('u1')
    mat=np.stack([np.full_like(rr,255),rr,np.zeros_like(rr)],axis=2)
    return [Image.fromarray(a) for a in (np.rint(np.clip(orig,0,255)).astype('u1'), normal, mat)]

def codec(image,edge,quality,lossless=False):
    im=image.resize((edge,edge),Image.Resampling.LANCZOS)
    b=io.BytesIO()
    # Pillow extension uses libwebp; no change to color-channel interpretation.
    im.save(b,'WEBP',quality=quality,method=6,lossless=lossless)
    return b.getvalue()

