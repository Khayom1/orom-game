#!/usr/bin/env python3
"""Signed-depth CPU contact map from exact Godot observations; not an engine screenshot."""
from __future__ import annotations

import argparse
from io import BytesIO
import json
import math
from pathlib import Path
import re
import sys

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[2] / "prototypes" / "jarvis3" / HERE.name))
from prepare import DOCS, GROUND, WATER, check, reads, sha

W, H = 760, 584
LEFT, TOP, BW, BH = 30, 103, 700, 410
X0, Z1 = -5.86, 5.0
DX, DZ = 11.72/BW, 10.82/BH
X, Z = np.meshgrid(X0 + np.arange(BW)*DX, Z1 - np.arange(BH)*DZ)
INK = "#e9ede2"
MUTED = "#abc2b6"


def smooth(a,b,x):
    fraction = np.clip((x-a)/(b-a),0,1)
    return fraction*fraction*(3-2*fraction)


def coast(x):
    return 1.1 + .58*np.sin(.47*x) + .18*np.sin(1.12*x) + .82*np.sin(.091*x)


def bank(x,z):
    d = z-coast(x)
    return np.clip(.119*d+.074*np.minimum(d+2.5,0),-3.6,.82) + .017*np.sin(1.7*x+.8*z) + .012*np.sin(.67*x-1.65*z)


def pinned_color(raw):
    nums = re.search(rb"albedo_color = Color\(([^)]*)\)",raw).group(1).split(b",")
    return np.array([float(n) for n in nums[:3]])


def pin_texture(raw):
    with Image.open(BytesIO(raw)) as im:
        check(im.size == (128,128),"wrong source texture")
        return np.asarray(im.convert("RGB"))/255.0


def stage(inputs, level, t):
    terrain = bank(X,Z)
    d = level-terrain
    wet = 1-smooth(.065,.245,-d)
    rgb_dry = pinned_color(inputs[GROUND+"dry.tres"])
    rgb_wet = pinned_color(inputs[GROUND+"wet.tres"])
    ground = (1-wet[...,None])*rgb_dry + wet[...,None]*rgb_wet
    # Raised display palette balances the otherwise quite dark imported samples;
    # exact producer colors and native shading are not being re-baselined.
    noise = .065*np.sin(39.1*X+np.sin(23.8*Z))*np.cos(31.3*Z) + .065*np.sin(3.9*X+2.9*Z)*np.sin(2.05*X-3.32*Z)
    ground *= (1.23+noise[...,None])
    u = (np.floor((.39*X + .009*t)*128).astype(int)%128)
    v = (np.floor((.39*Z + .019*t)*128).astype(int)%128)
    normales = pin_texture(inputs[WATER+"ripple_1.png"])[v,u]
    foams = pin_texture(inputs[WATER+"foam_1.png"])[v,u,0]
    s = 1-smooth(.03,.96,d)
    water = (1-s[...,None])*np.array([.096,.24,.27]) + s[...,None]*np.array([.32,.53,.43])
    water += (normales[...,0,None]-.5)*.065 + (normales[...,1,None]-.5)*.045
    wash = np.sin(1.49*t - (Z-coast(X))*1.92 + .60*np.sin(.73*X+.25*t))*0.018
    foam = (1-smooth(.015,.141,d+wash))*foams*.67
    water = water*(1-foam[...,None])+foam[...,None]*np.array([.83,.89,.81])
    rgb = np.where(d[...,None] >= 0,water,ground)
    return Image.fromarray(np.clip(rgb*255,0,255).astype("uint8")),d


def screen(x,z):
    return ((x-X0)/DX,(Z1-z)/DZ)


def pos(row):
    return np.array(row["p"])/1e6


def rgba(color, a):
    return (*color,round(255*min(1,max(0,a))))


def draw_cues(background, depth, lanes):
    im = background.convert("RGBA")
    colors = [(47,28,17),(209,248,221),(230,254,235)]
    for k, lane in enumerate(lanes):
        for row in lane:
            x, _, z = pos(row)
            cx, cy = screen(x,z)
            age, strength = row["age"]/1e6,row["strength"]/1e6
            fade = 1-float(smooth(.43,1,age))
            overlay = Image.new("RGBA",im.size)
            draw = ImageDraw.Draw(overlay)
            if k == 0:
                a = row["bearing"]/1e6
                for shape in [
                    [(-.055,-.114),(-.028,-.148),(.03,-.149),(.061,-.12),(.066,-.083),(.056,-.036),(.027,-.005),(-.046,-.008),(-.061,-.049)],
                    [(-.041,.025),(.029,.023),(.041,.042),(.036,.108),(.020,.132),(-.029,.132),(-.048,.107)],
                    [(.032,-.01),(.047,-.014),(.040,.036),(.024,.029)],
                ]:
                    shape = [(u*row["side"],v) for u,v in shape]
                    points = [screen(x+u*math.cos(a)+v*math.sin(a), z-u*math.sin(a)+v*math.cos(a)) for u,v in shape]
                    draw.polygon(points,fill=rgba(colors[k],(.56 if row["variant"]=="dry" else .86)*fade))
            elif k == 1:
                r = (.08+age*.72)*(.79+.42*strength)
                for rr, alpha in ((r,.71),(r*.64,.34)):
                    rx,ry = rr/DX,rr/DZ
                    draw.ellipse((cx-rx,cy-ry,cx+rx,cy+ry),outline=rgba(colors[k],alpha*fade),width=2)
            else:
                radius = (.067+age*.30)*strength
                for i in range(7):
                    a = i*math.tau/7+row["birth"]*.61
                    ox,oy = math.cos(a)*radius/DX,math.sin(a)*radius/DZ
                    draw.line((cx+ox*.16,cy+oy*.16,cx+ox*.53,cy+oy*.53-2),
                              fill=rgba(colors[k],.83*fade),width=2)
                    draw.ellipse((cx+ox-1.4,cy+oy-1.4,cx+ox+1.4,cy+oy+1.4),fill=rgba(colors[k],.7*fade))
            if k:
                a = np.asarray(overlay.getchannel("A")).copy()
                a[depth<.018] = 0
                overlay.putalpha(Image.fromarray(a))
            im = Image.alpha_composite(im,overlay)
    return im.convert("RGB")


def render(data, files, profile):
    case = data[profile]
    gallery = next(g for g in case["gallery"] if g["tick"] == 161)
    level = case["water_level"]/1e6
    base, d = stage(files,level,gallery["tick"]/60)
    textured = draw_cues(base,d,gallery["lanes"])
    channels = np.asarray(ImageChops.difference(textured,base))
    changed = int(np.count_nonzero(np.max(channels,axis=-1)))
    check(changed > 400,"visual cue coverage absent")
    empty = draw_cues(base,d,[[],[],[]])
    check(ImageChops.difference(base,empty).getbbox() is None,"empty control changed surface")
    image = Image.new("RGB",(W,H),"#132927")
    image.paste(textured,(LEFT,TOP))
    draw = ImageDraw.Draw(image)
    small, regular, title = [ImageFont.load_default(size=k) for k in (12,15,35)]
    draw.text((30,20),"OROM  /  LR-123 B4     |     SURFACE RESPONSE STUDY",font=small,fill=MUTED)
    draw.text((29,38),"Where the shore gets wet",font=title,fill=INK)
    draw.text((31,81),f"{'Calm' if not level else 'Raised water'}    +{level:.2f} m    |    tick 161 / 60 Hz",font=small,fill=MUTED)
    draw.rectangle((LEFT-1,TOP-1,LEFT+BW,TOP+BH),outline="#759b89",width=1)
    draw.rounded_rectangle((41,116,185,140),radius=3,fill="#243d35")
    draw.text((50,122),"CPU contact map",font=small,fill=INK)

    def tag(row, title, label):
        x,_,z = pos(row)
        cx,cy = screen(x,z)
        point = (LEFT+cx,TOP+cy)
        lx,ly = label
        bounds = draw.textbbox((lx,ly),title,font=small)
        width = bounds[2]-bounds[0]
        draw.line((point,(lx+width/2,ly+6)),fill="#dfefce",width=1)
        draw.ellipse((point[0]-2,point[1]-2,point[0]+2,point[1]+2),fill="#fff4cc")
        draw.rounded_rectangle((lx-7,ly-5,lx+width+8,ly+16),radius=3,fill="#243d35")
        draw.text(label,title,font=small,fill=INK)

    walking = {k: [e for e in case["walking"] if e["kind"] == k] for k in ("wet","dry","water")}
    tag(walking["dry"][0],"Dry print", (602,127))
    tag(walking["wet"][-1],"Wet print", (608,204 if not level else 173))
    tag(walking["water"][-1],"Wade ripple", (611,334))
    tag(case["stone"][0],"First skip", (110,316))
    tag(case["stone"][2],"Sinks after two skips", (223,395))
    tag(case["stone"][3],"Steep drop: sinks", (411,452))
    x = LEFT+20
    y = TOP+BH-24
    draw.line((x,y,x+1/DX,y),fill="#ecf2df",width=2)
    draw.text((x,y+3),"1 m",font=small,fill=INK)
    draw.text((31,532),"Fixed shoreline trace  |  Native Godot contacts, CPU projection",font=regular,fill=INK)
    counts = case["by_material"]
    draw.text((31,556),f"Foot probe: {counts['dry']} dry   {counts['wet']} wet   {counts['guard']} guarded   {counts['water']} wade",
              font=small,fill=MUTED)
    bytebuf = BytesIO()
    image.quantize(colors=112).save(bytebuf,format="PNG",optimize=True)
    raw = bytebuf.getvalue()
    check(0 < len(raw) < 180000,"portable image over budget")
    return raw, changed


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--git-dir",required=True,type=Path)
    parser.add_argument("--emit",action="store_true")
    args = parser.parse_args()
    files = reads(args.git_dir.resolve())
    data = json.loads((DOCS/"fixture.json").read_bytes())
    for k in ("calm","raised"):
        raw,changed = render(data,files,k)
        p = DOCS/f"cpu-{k}.png"
        if args.emit:
            p.write_bytes(raw)
        check(raw == p.read_bytes(),"CPU evidence byte mismatch")
        print(k,len(raw),sha(raw),"cue pixels",changed)


if __name__ == "__main__":
    main()
