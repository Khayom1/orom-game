#!/usr/bin/env python3
"""Bake daylight vapor masks, not a photographed sky or terrain replacement.

Pass the 8192x4096 Poly Haven CC0 tonemapped JPG for kloppenheim_06_puresky.
The original solar disc is below the horizon cut. Broad sunset color and glow
are removed; masks are relit by OROM's own sky. No imagery is fetched by the game.
Usage: python tools/build_orom_cloud_optics.py /path/to/source.jpg
"""
import argparse, hashlib
from pathlib import Path
import numpy as np
from scipy import ndimage as nd
from PIL import Image

W,H=3072,768
def smooth(a,b,x):
    t=np.clip((x-a)/(b-a),0.,1.);return t*t*(3.-2.*t)

def bake(source):
    if hashlib.md5(source.read_bytes()).hexdigest() != "958a8792cecb20d602dab110ebc23e06":
        raise ValueError("Need the unmodified Poly Haven tone-mapped JPG listed in THIRD_PARTY_NOTICES.md")
    with Image.open(source) as im:
        if im.size!=(8192,4096): raise ValueError("unexpected projection")
        upper=im.crop((0,0,im.width,im.height//2)).resize((W,H),Image.Resampling.LANCZOS)
        rgb=np.asarray(upper,dtype='float32')[::-1]/255.
    r,g,b=rgb[:,:,0],rgb[:,:,1],rgb[:,:,2]
    lum=r*.2126+g*.7152+b*.0722
    # Sample the lower envelope on a coarse grid to reject broad sky and
    # sunset haze, without erasing the correlated fine form of each cloud.
    def clear(x):
        little=np.asarray(Image.fromarray(x).resize((384,96),Image.Resampling.BOX))
        opened=nd.grey_opening(little,size=(9,31),mode=('nearest','wrap'))
        opened=nd.gaussian_filter(opened,(1.2,2.4),mode=('nearest','wrap'))
        big=np.asarray(Image.fromarray(opened).resize((W,H),Image.Resampling.BILINEAR))
        return big
    white=r/(np.maximum(b,.06))
    chroma=white-clear(white)
    lum_resid=lum-clear(lum)
    form=smooth(.034,.26,chroma+.37*lum_resid)
    # No direct reproduction of photographed sunlight, which was very low.
    alt=(np.arange(H,dtype='float32')[:,None]+.5)/H*90.
    horizon=smooth(3.,8.,alt)
    alpha=form*horizon
    # Local relief inside a bank, independent of the source exposure gradient.
    surround=nd.gaussian_filter(lum,(7,13),mode=('nearest','wrap'))
    light=np.clip(.42+1.85*(lum-surround)+1.15*lum_resid,0.,1.)
    veil=smooth(.010,.050,chroma+.42*lum_resid)*(1.-form)*horizon
    # Zenith is a single angular point despite thousands of wrapped longitudes.
    data=np.stack((alpha,light,veil),axis=-1)
    pole=smooth(85.5,89.9,alt)[:,:,None]
    data=data*(1.-pole)+data.mean(axis=1,keepdims=True)*pole
    # Place a cloud-rich source quadrant toward the Panj street; no moving sky.
    data=np.roll(data,round(-.17*W),axis=1)
    data[-1,:,:]=data[-1,:,:].mean(axis=0)
    return Image.fromarray((np.clip(data,0,1)*255+.5).astype('uint8'))
if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('source',type=Path)
    p.add_argument('--out',type=Path,default=Path(__file__).resolve().parents[1]/'game/yozgand/clear_sky_optics.png')
    a=p.parse_args();bake(a.source).save(a.out,optimize=True)
