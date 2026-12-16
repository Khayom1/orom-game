"""Render exact source PNGs at matching metre scales and under one side light."""
import argparse
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy.ndimage import map_coordinates

from audit import OLD, maps
from make import OUT, ROOT, SETS

PAPER = "#F1EEE5"
INK = "#203C32"
ACCENT = "#97582E"
LIGHT = np.array([-.58,.37,.53])
LIGHT /= np.linalg.norm(LIGHT)
VIEW = np.array([0.,-.66,.75])
VIEW /= np.linalg.norm(VIEW)
HALF = LIGHT+VIEW
HALF /= np.linalg.norm(HALF)
FONTS = Path("/usr/share/fonts/truetype/dejavu")


def rgb(a):
    lin = np.clip(a,0,1)
    return np.rint(255*np.where(lin <= .0031308, lin*12.92, 1.055*lin**(1/2.4)-.055)).astype(np.uint8)


def linear(a):
    return np.where(a <= .04045,a/12.92, ((a+.055)/1.055)**2.4)


def shade(rgb, normals, rough):
    n = normals*2-1
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    diffuse = np.maximum(0, n @ LIGHT)[...,None]
    spec = np.maximum(0,n@HALF)**(12+110*(1-rough))
    return linear(rgb)*(.22+1.0*diffuse) + ((1-rough)**2*.18*spec)[...,None]


def draw_tile(block, width,height, extent, period, rotate, close=False):
    # Both columns get identical frame, height and texture sampling.
    d = 2
    y, x = np.mgrid[:height*d,:width*d]
    u,v = (x+.5)/(width*d), (y+.5)/(height*d)
    if rotate:
        u, v = v, u
    a, b = extent
    # Axes are physical +U,+V, except track rotated 90° on the page to
    # emphasize its V progression. Flip the tilt to keep positive scale.
    X, Z = u*a, v*b
    if close:
        X,Z = X+a*.48, Z+b*.33
    coords = [Z*block[0].shape[0]/period[1]-.5, X*block[0].shape[1]/period[0]-.5]
    def sample(m):
        if m.ndim==3:
            return np.stack([map_coordinates(x, coords, order=1, mode="grid-wrap") for x in m.transpose(2,0,1)],axis=2)
        return map_coordinates(m,coords,order=1,mode="grid-wrap")
    lit = shade(*map(sample,block))
    # Average diagnostic light in linear space before sRGB.
    lit = lit.reshape(height,d,width,d,3).mean((1,3))
    return Image.fromarray(rgb(lit))


def plate(assets, key, dest):
    rotate = key == "cart_long"
    title = "Cart lane · compacted ruts" if rotate else "Canal silt · wet and drying"
    extent = (3.2,12.8) if rotate else (6.4,6.4)
    small = (1.05,4.2) if rotate else (1.75,1.75)
    block_h = 153 if rotate else 570
    close_h = 153 if rotate else 242
    w=586
    h=block_h+close_h+219
    im = Image.new("RGB",(1288,h),PAPER)
    d = ImageDraw.Draw(im)
    def caption(x,y,s,size,weight="",family="Sans",fill=INK):
        prefix = "DejaVu"+family+("-"+weight if weight else "")
        d.text((x,y),s,fill=fill,font=ImageFont.truetype(str(FONTS/(prefix+".ttf")),size))
    d.rectangle((0,0,im.width,87),fill="#1D3B32")
    caption(44,14,title,36,"Bold","Serif","#FFF9F0")
    caption(47,60,"OROM     /     LR-080     /     SAME SCALE     /     FROM SOURCE MAPS",13,"","SansMono","#E9B28F")
    _,size,new,_=SETS[key]
    old = tuple(256*m/s for m,s in zip(new,size))
    for i, (asset,period) in enumerate(zip(assets[key],(old,new))):
        x=46+i*610
        line = "Original #76" if i==0 else "Reauthored LR-080"
        caption(x,107,line,22,"Bold")
        caption(x+(255 if rotate else 267),112,f"Repeat {period[0]:.1f} × {period[1]:.1f} m",16,"","SansMono",ACCENT)
        im.paste(draw_tile(asset,w,block_h,extent,period,rotate), (x,143))
        t = w* (3.2 if rotate else 1.6) / (extent[1] if rotate else extent[0])
        for j in range(5):
            tick=x+round(t*j)
            d.line((tick,143+block_h,tick,150+block_h),fill=INK,width=2)
        caption(x,154+block_h,f"Main footprint {extent[0]:.1f} × {extent[1]:.1f} m",15)
        if rotate:
            caption(x+290,154+block_h,"Long axis is V →",15)
        else:
            caption(x+351,154+block_h,"Ticks: 1.6 m along U",15)
        # Square silt closeup aligned left; right side gives raw roughness
        # at the same near-scale inset to check retained granularity.
        y=184+block_h
        if rotate:
            im.paste(draw_tile(asset,w,close_h,small,period,rotate,True),(x,y))
        else:
            im.paste(draw_tile(asset,close_h,close_h,small,period,False,True),(x,y))
            xx, zz = np.meshgrid((np.arange(close_h)+.5)/close_h,(np.arange(close_h)+.5)/close_h)
            coords = [(zz+.33)*small[1]*asset[2].shape[0]/period[1]-.5,
                      (xx+.48)*small[0]*asset[2].shape[1]/period[0]-.5]
            rough = map_coordinates(asset[2],coords,order=1,mode="grid-wrap")
            im.paste(Image.fromarray(np.rint(rough*255).astype(np.uint8)).convert("RGB"), (x+close_h+8,y))
            caption(x+close_h*2+15, y+5, "Linear",12,"Bold")
            caption(x+close_h*2+15, y+23, "roughness",12,"Bold")
        caption(x,y+close_h+8,f"Fixed detail window: {small[0]:.2f} × {small[1]:.2f} m. Same light and framing.",14)
    im.save(dest,quality=90,subsampling=0,optimize=True)


if __name__=="__main__":
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument("old_checkout",type=Path)
    cli.add_argument("destination",type=Path)
    args=cli.parse_args()
    src,_=maps(args.old_checkout/OLD,ROOT/OUT)
    for k in SETS:
        plate(src,k,args.destination/f"{k}.jpg")
