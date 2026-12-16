"""Optional software comparison for the OROM riverside study. No engine required."""
from pathlib import Path
import argparse
import json
import math
import sys

import numpy as np
from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[1]))
import plate as p

DEFAULT = HERE.parents[5] / 'assets/rural/reference_pack_lr053/lr061/riverside'


def compare(key, item, angle, height):
    # Keep the same projection and world-space pivot for both meshes.
    eye = p.normalize([math.sin(angle), .30, math.cos(angle)])
    right = p.normalize(np.cross([0, 1, 0], eye))
    p.CAM = np.array([right, -np.cross(eye, right), eye]).T
    pair = [p.mesh(item['lod'][lod]['file']) for lod in ('near', 'far')]
    both = np.concatenate([x[0] for x in pair])@p.CAM
    mid = (both.min(axis=0)+both.max(axis=0))*.5
    scale = p.SIZE*min((p.CW-68)/np.ptp(both[:, 0]), (height-56)/np.ptp(both[:, 1]))
    origin = np.array((p.CW*.5, height*.5, 0))*p.SIZE-mid*scale
    pics, masks = zip(*(p.render(mesh, scale, origin, height) for mesh in pair))
    for mask in masks:
        if mask[:, [0, -1]].any() or mask[[0, -1], :].any():
            raise ValueError('cropped ' + key)
    a, b = masks
    return pics, (a & b).sum()/(a | b).sum(), scale/p.SIZE


def sheet(assets, title, tag, output):
    height = 290
    p.CW = 414
    image = Image.new('RGB', (p.W, 288+height*len(assets)), p.BACK)
    p.draw = draw = ImageDraw.Draw(image)
    p.label(44, 30, 'OROM    /    LR-061  +  LR-063                            PANJ    ·    '+tag,
            19, p.MOSS, True, 'SansMono')
    p.label(40, 67, title, 48, p.INK, True, 'Serif')
    for x, caption in [(45, 'GLB   /   OPAQUE'), (370, '01    NEAR'), (795, '02    FAR')]:
        p.label(x, 145, caption, 17, p.SUB, True, 'SansMono')
    y = 182
    for key, item in assets:
        masks = []
        for degrees in (27, 117, 207, 297):
            pics, iou, ppm = compare(key, item, math.radians(degrees), height-8)
            masks.append(iou)
            if degrees != 27:
                continue
            for i, picture in enumerate(pics):
                image.paste(picture, (348+i*p.CW, y+4))
            draw.line((44, y, p.W-44, y), fill='#c6cab8', width=2)
            name, note = item['label'].split(' | ')
            p.label(44, y+22, name, 27, p.INK, True)
            p.label(45, y+62, note, 18, p.SUB)
            n, f = (item['lod'][lod]['triangles'] for lod in ('near', 'far'))
            p.label(45, y+102, f'{n:,}  →  {f:,} tri', 18, p.MOSS, True, 'SansMono')
            length = max(x for x in (.05, .1, .25, .5, 1., 2.) if ppm*x < 136)
            end = 45+round(ppm*length)
            row = y+247
            draw.line((45, row, end, row), fill=p.INK, width=2)
            for x in (45, end):
                draw.line((x, row-4, x, row+4), fill=p.INK, width=2)
            p.label(end+12, row-11, f'{length:g} m', 16, p.SUB, False, 'SansMono')
        print(key, ' / '.join(f'{v:.3f}' for v in masks))
        if min(masks) < .70:
            raise ValueError('silhouette drift: '+key)
        p.label(45, y+151, 'IoU  /  27° 117° 207° 297°', 15, p.SUB, True, 'SansMono')
        p.label(45, y+180, '  '.join(f'{score:.3f}' for score in masks),
                16, p.SUB, False, 'SansMono')
        y += height
    draw.line((44, y, p.W-44, y), fill='#c6cab8', width=2)
    p.label(44, y+20, 'Each pair shares a camera and scale. Rows use different scales.', 20, p.INK, True)
    p.label(44, y+56, 'Software rendering from GLB at 27° azimuth. Shadows are illustrative; not a game capture.', 18, p.SUB)
    image.quantize(256, dither=Image.Dither.NONE).save(output)


if __name__ == '__main__':
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument('output', type=Path)
    cli.add_argument('--pack', type=Path, default=DEFAULT)
    args = cli.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    p.PACK = args.pack
    plants = list(json.loads((p.PACK/'inventory.json').read_bytes())['assets'].items())
    sheet(plants[1:7], 'Grasses & spring flowers', '01 / 03', args.output/'flora.png')
    sheet(plants[7:13], 'Field crops & shrubs', '02 / 03', args.output/'field.png')
    sheet(plants[13:]+plants[:1], 'Mixed plantings & bank willow', '03 / 03', args.output/'groups.png')
