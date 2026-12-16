"""Rasterize the committed meshes directly with a shared camera per near/far pair.

Optional evidence builder: Python, NumPy, Pillow and DejaVu fonts. No engine,
external assets or network. Shadows are flat projections for contact context.
"""
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

from check import PACK, decode


def normalize(v):
    return np.array(v)/np.linalg.norm(v)


EYE = normalize([.49, .32, .84])
RIGHT = normalize(np.cross([0, 1, 0], EYE))
CAM = np.array([RIGHT, -np.cross(EYE, RIGHT), EYE]).T
SUN = normalize([-.65, 1, .4])
INK = '#193d33'
SUB = '#626e67'
MOSS = '#698038'
BACK = '#f5f3eb'
SIZE = 2
W = 1220
H = 1810
CW = 424


def mesh(file):
    p, n, colors, faces, _ = decode((PACK/file).read_bytes())
    light = np.maximum(0, np.array(n)@SUN)*.74+.41
    color = np.array(colors)[:, :3]/255*light[:, None]
    return np.array(p), color, np.array(faces)


def render(model, scale, origin, height):
    pos, linear, faces = model
    w, h = SIZE*CW, SIZE*height
    xyz = pos@CAM * scale + origin
    z = np.full((h, w), -np.inf)
    surface = Image.new('RGB', (w, h), BACK)
    back = ImageDraw.Draw(surface)
    shadow = pos.copy()
    shadow -= pos[:, 1:2]*np.array([-.18, 1., .06])
    shadow = np.rint(shadow@CAM * scale + origin).astype(int)
    for tri in faces:
        back.polygon(shadow[tri, :2].flatten().tolist(), fill='#dfdfd1')
    rgb = np.array(surface)
    for tri in faces:
        a, b, c = xyz[tri]
        d, e = b-a, c-a
        denom = d[0]*e[1]-d[1]*e[0]
        if denom >= -1e-8:
            continue
        left, top = np.maximum(0, np.floor(xyz[tri, :2].min(axis=0))).astype(int)
        right, bottom = np.minimum((w, h), np.ceil(xyz[tri, :2].max(axis=0))).astype(int)
        if left >= right or top >= bottom:
            continue
        y, x = np.ogrid[top:bottom, left:right]
        x, y = x+.5-a[0], y+.5-a[1]
        u, v = (x*e[1]-y*e[0])/denom, (y*d[0]-x*d[1])/denom
        depth = a[2]+u*d[2]+v*e[2]
        patch = z[top:bottom, left:right]
        keep = (u >= 0) & (v >= 0) & (u+v <= 1) & (depth > patch)
        patch[keep] = depth[keep]
        ca, cb, cc = linear[tri]
        light = ca+(cb-ca)*u[keep, None]+(cc-ca)*v[keep, None]
        rgb[top:bottom, left:right][keep] = np.clip(255*(1.055*light**(1/2.4)-.055), 0, 255)
    return Image.fromarray(rgb).resize((CW, height), Image.Resampling.LANCZOS), np.isfinite(z)


def label(x, y, s, size, color=INK, bold=False, face='Sans'):
    font = ImageFont.truetype('DejaVu'+face+('-Bold' if bold else '')+'.ttf', size)
    draw.text((x, y), s, font=font, fill=color)


if __name__ == '__main__':
    image = Image.new('RGB', (W, H), BACK)
    draw = ImageDraw.Draw(image)
    inv = json.loads((PACK/'inventory.json').read_bytes())
    label(44, 32, 'OROM    /    BOGHISTON                                      LR-053    ·    RURAL ASSET STUDY', 19, MOSS, True, 'SansMono')
    label(40, 70, 'Orchard & river edge', 52, INK, True, 'Serif')
    label(45, 148, 'GLB   /   OPAQUE', 17, SUB, True, 'SansMono')
    label(370, 148, '01    NEAR', 17, SUB, True, 'SansMono')
    label(798, 148, '02    FAR', 17, SUB, True, 'SansMono')
    y = 184
    for (key, a), height in zip(inv['assets'].items(), [403, 331, 231, 222, 281]):
        pair = [mesh(a['lod'][lod]['file']) for lod in ('near', 'far')]
        both = np.concatenate([x[0] for x in pair])@CAM
        mid = (both.min(axis=0)+both.max(axis=0))*.5
        scale = SIZE*min((CW-68)/np.ptp(both[:, 0]), (height-56)/np.ptp(both[:, 1]))
        origin = np.array((CW*.5, height*.5, 0))*SIZE-mid*scale
        masks = []
        for i, model in enumerate(pair):
            picture, mask = render(model, scale, origin, height-10)
            image.paste(picture, (336+CW*i, y+5))
            masks.append(mask)
        a0, a1 = masks
        overlap = (a0 & a1).sum()/(a0 | a1).sum()
        print(f'{key}: silhouette IoU {overlap:.3f}')
        assert overlap > .69 and all(not (m[:, [0, -1]].any() or m[[0, -1], :].any()) for m in masks)
        draw.line((44, y, W-44, y), fill='#c6cab8', width=2)
        title, note = a['label'].split(' | ')
        label(44, y+31, title, 30, INK, True)
        label(45, y+77, note, 19, SUB)
        n, f = (a['lod'][lod]['triangles'] for lod in ('near', 'far'))
        label(45, y+118, f'{n:,}  →  {f:,} tri', 18, MOSS, True, 'SansMono')
        length = max(x for x in (.05, .10, .25, .5, 1, 2) if scale*x/SIZE < 141)
        end = 45+round(scale*length/SIZE)
        row = y+height-47
        draw.line((45, row, end, row), fill=INK, width=2)
        for x in (45, end):
            draw.line((x, row-4, x, row+4), fill=INK, width=2)
        label(end+12, row-11, f'{length:g} m', 16, SUB, False, 'SansMono')
        y += height
    draw.line((44, y, W-44, y), fill='#c6cab8', width=2)
    label(44, y+22, 'Each pair shares one scale and camera.  Different rows use different scales.', 20, INK, True)
    label(44, y+59, 'Orthographic software inspection of the GLBs.  No game capture or device performance claim.', 18, SUB)
    image.quantize(256, dither=Image.Dither.NONE).save(Path(__file__).with_name('plate.png'))
