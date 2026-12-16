#!/usr/bin/env python3
"""CPU evidence card. Native observations and exact producer bytes, not Godot pixels."""
from __future__ import annotations
import argparse
import base64
from io import BytesIO
import json
import math
from pathlib import Path
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageChops

HERE = Path(__file__).resolve().parent
sys.path.insert(0,str(HERE.parents[2]/"prototypes"/"jarvis3"/HERE.name))
from prepare import DOCS, PLANT, WATER, check, reads, sha

PW,PH = 480,295
BG = "#152724"
FG = "#dce9db"
MUTE = "#a9beb2"
REF = "#759589"
TEAL = "#b3eab4"
MILK = "#d5f4e6"
DIRECTION = np.array([.8,.6])
CENTER = np.array([-.23,.16])
AXES = np.array([1.68,1.02])
U,V = 58,34
XP,YP = PW/2,PH*.49
X,Z = np.meshgrid((np.arange(PW)-XP)/U,(np.arange(PH)-YP)/V)
DIST = np.sqrt(((X-CENTER[0])/AXES[0])**2+((Z-CENTER[1])/AXES[1])**2)
MASK = (abs(X)<=3.45)&(abs(Z)<=2.48)
RADII = [.066,.132,.216]
FONT = {s:ImageFont.load_default(size=s) for s in (12,14,18,29,36)}


def read_gltf(raw):
    obj = json.loads(raw)
    blob = base64.b64decode(obj["buffers"][0]["uri"].split(",",1)[1],validate=True)
    check(len(blob)==7680 and obj["nodes"][0]["mesh"]==0,"unexpected producer data")
    def accessor(i,width):
        access = obj["accessors"][i]
        view = obj["bufferViews"][access["bufferView"]]
        check(access["componentType"]==5126 and access["count"]==192 and "byteStride" not in view,
              "unsupported producer accessor")
        return np.frombuffer(blob,dtype="<f4",count=192*width,offset=view["byteOffset"]).reshape(-1,3,width)
    return accessor(0,3),accessor(2,4)


def project(p):
    return (XP+U*p[0],YP+V*p[2]-p[1]*56)


def tex(data):
    with Image.open(BytesIO(data)) as im:
        check(im.size == (128,128),"texture dimensions")
        return np.asarray(im.convert("RGB"))/255.0


def panel(snapshot, pins, show_rain=True):
    wind = snapshot["wind_bp"]/10_000
    wet = snapshot["wet_bp"]/10_000
    t = snapshot["tick"]/60
    s = (.78-DIST)/.22+1
    s = np.clip(s,0,1)
    seal = s*s*(3-2*s)
    u = np.floor((X*.71-.8*t*(.006+.026*wind))*128).astype(int)%128
    v = np.floor((Z*.71-.6*t*(.006+.026*wind))*128).astype(int)%128
    ripple = tex(pins[WATER+"ripple_1.png"])[v,u,:2]*2-1
    foam = tex(pins[WATER+"foam_1.png"])[v,u,:1]
    clay = np.array([.46,.41,.32])
    puddle = np.array([.13,.31,.27])+ripple[...,:1]*.046+ripple[...,1:2]*.021+foam*.034
    seal = (seal*wet)[...,None]
    fill = clay*.74*(1-seal)+puddle*seal
    color = clay*(1-wet)+fill*wet
    flecks = .012*np.sin(X*32+np.cos(Z*37))+.017*np.sin(X*5.8)*np.sin(Z*6.4)
    plate = np.where((DIST<=1)[...,None],color,clay+flecks[...,None])
    plate = np.where(MASK[...,None],plate,np.array([.115,.188,.163]))
    im = Image.fromarray((np.clip(plate,0,1)*255).astype("uint8")).convert("RGBA")
    layer = Image.new("RGBA",im.size)
    d = ImageDraw.Draw(layer)
    points, colors = read_gltf(pins[PLANT])
    mask = points.copy()
    phase = snapshot["tick"]%240/240+.125
    sway = snapshot["shader_sway_um"]/1e6*math.sin(math.tau*phase)*colors[:,:,3]**2
    mask[:,:,0] += .8*sway
    mask[:,:,2] += .6*sway
    # Simple CPU triangle ordering for the exact small producer model.
    for j in range(3):
        offset = np.array([1.30+.66*j,.001,-1.75+(j%2)*.45])
        d.ellipse((project(offset)[0]-18,project(offset)[1]-5,project(offset)[0]+18,project(offset)[1]+7),
                  fill=(24,43,30,108))
        for i in np.argsort(np.mean(mask[:,:,2],axis=1)):
            c = np.clip(np.mean(colors[i,:,:3],axis=0)*189+27,0,255).astype(int)
            d.polygon([project(p+offset) for p in mask[i]],fill=tuple(c)+(255,))
    im = Image.alpha_composite(im,layer)
    if not show_rain:
        return im.convert("RGB")
    layer = Image.new("RGBA",im.size)
    d = ImageDraw.Draw(layer)
    for _,p,_,frame in snapshot["pulses"]:
        x,y = project(np.asarray(p)/1e6)
        r = RADII[frame]
        d.ellipse((x-r*U,y-r*V,x+r*U,y+r*V),outline=(206,245,227,[204,126,72][frame]),width=2)
    alpha = np.asarray(layer.getchannel("A")).copy()
    alpha[DIST>.98]=0
    layer.putalpha(Image.fromarray(alpha))
    im = Image.alpha_composite(im,layer)
    layer = Image.new("RGBA",im.size)
    d = ImageDraw.Draw(layer)
    for ident,p,vv in snapshot["raindrops"]:
        p = np.asarray(p)/1e6
        dxy = -DIRECTION*wind*1.55/(vv/1e6)
        p_end = p+np.array([dxy[0],1.,dxy[1]])*.24
        # The short component rises against the measured/assigned gust.
        d.line((project(p),project(p_end)),fill=(213,246,235,164),width=2)
        d.ellipse((project(p)[0]-1,project(p)[1]-1,project(p)[0]+1,project(p)[1]+1),
                  fill=(230,251,236,182))
    return Image.alpha_composite(im,layer).convert("RGB")


def changed(a,b):
    return int(np.count_nonzero(np.max(np.asarray(ImageChops.difference(a,b)),axis=-1)))


def create(trace, pins):
    cases = trace["results"]
    image = Image.new("RGB",(1040,713),BG)
    d = ImageDraw.Draw(image)
    d.text((28,17),"OROM  /  LR-123 B4     |     WEATHER CUE STUDY",font=FONT[12],fill=MUTE)
    d.text((27,34),"Same rain, different wind",font=FONT[36],fill=FG)
    d.text((30,82),"CPU projection of native toy contacts, rain slots and pinned foliage",font=FONT[14],fill=MUTE)
    for k,title,offset in (("rain","Rain only",24),("storm","Rain + gust",536)):
        snap = next(v for v in cases[k]["snapshots"] if v["tick"] == 72)
        crop = panel(snap,pins)
        delta = changed(crop,panel(snap,pins,False))
        check(delta > 190,"missing cue rendering")
        image.paste(crop,(offset,116))
        d = ImageDraw.Draw(image)
        d.rectangle((offset-1,115,offset+PW,411),outline=REF,width=1)
        d.rounded_rectangle((offset+12,127,offset+160,151),radius=3,fill="#1b3229")
        d.text((offset+22,131),title,font=FONT[14],fill=FG)
        d.text((offset+13,420),f"Tick 72  |  {len(snap['raindrops'])} streaks  /  {len(snap['pulses'])} ring cues",font=FONT[14],fill=MUTE)
        d.text((offset+13,442),f"Smoothed gust {snap['wind_bp']/100:.0f}%   |   wetness {snap['wet_bp']/100:.0f}%",font=FONT[12],fill=MUTE)
        print(k,"changed cue pixels",delta)
    off = next(v for v in cases["off"]["snapshots"] if v["tick"] == 123)
    check(changed(panel(off,pins),panel(off,pins,False))==0,"off map has visible cues")
    d.text((30,485),"Gust response",font=FONT[18],fill=FG)
    d.text((181,489),"command",font=FONT[12],fill=REF)
    d.text((257,489),"smoothed",font=FONT[12],fill=TEAL)
    d.text((540,485),"Hard-off control",font=FONT[18],fill=FG)
    d.text((541,513),"At tick 123, rain streaks and rings clear immediately.",font=FONT[14],fill=MUTE)
    stats = cases["off"]["stats"]
    d.text((541,542),f"{stats['off_retired_drops']} streaks / {stats['off_retired_pulses']} rings retired",font=FONT[18],fill=TEAL)
    d.text((541,579),"No emit debt carries across the disabled interval.",font=FONT[14],fill=MUTE)
    d.text((541,602),"The fixture starts a new budget when effects resume.",font=FONT[14],fill=MUTE)
    x0,y0,ww,hh = (31,514,474,112)
    index = (3,4)
    for y in [y0,y0+hh/2,y0+hh]:
        d.line((x0,y,x0+ww,y),fill="#3d574e")
    for column,c in zip(index,(REF,TEAL)):
        series = [(x0+r[0]*ww/240,y0+hh*(1-r[column]/10000)) for r in cases["storm"]["ticks"][:240]]
        d.line(series,fill=c,width=2 if column==3 else 3)
    for x in (0,60,120,180,240):
        d.text((x0+x*ww/240-4,y0+hh+5),str(x),font=FONT[12],fill=MUTE)
    d.text((30,678),"Software evidence only. Godot 4.6.3 headless replays validated scene state and swept ray contacts.",font=FONT[14],fill=MUTE)
    output = BytesIO()
    image.quantize(colors=112).save(output,format="PNG",optimize=True)
    return output.getvalue()


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--git-dir",type=Path,required=True)
    p.add_argument("--emit",action="store_true")
    a=p.parse_args()
    raw=create(json.loads((DOCS/"fixture.json").read_bytes()),reads(a.git_dir.resolve()))
    check(0 < len(raw) < 180000,"unportable preview")
    dest=DOCS/"cpu-weather.png"
    if a.emit:
        dest.write_bytes(raw)
    check(raw==dest.read_bytes(),"preview evidence differs")
    print(len(raw),sha(raw))


if __name__ == "__main__":
    main()
