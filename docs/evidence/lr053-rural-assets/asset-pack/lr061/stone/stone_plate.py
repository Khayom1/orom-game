"""Side-by-side geometry inspection. Requires NumPy, Pillow and DejaVu fonts."""
from pathlib import Path
import json
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[1]))
import plate  # noqa: E402
import numpy as np  # noqa: E402
from PIL import Image, ImageDraw  # noqa: E402

plate.PACK = HERE.parents[5] / 'assets/rural/reference_pack_lr053/lr061/stone'


def draw_pair(models, eye, height, y, canvas):
    right = plate.normalize(np.cross([0, 1, 0], eye))
    plate.CAM = np.array([right, -np.cross(eye, right), eye]).T
    both = np.concatenate([m[0] for m in models]) @ plate.CAM
    mid = (both.min(axis=0)+both.max(axis=0)) * .5
    scale = plate.SIZE*min((plate.CW-48)/np.ptp(both[:, 0]), (height-52)/np.ptp(both[:, 1]))
    origin = np.array((plate.CW*.5, height*.5, 0))*plate.SIZE-mid*scale
    masks = []
    for i, model in enumerate(models):
        picture, mask = plate.render(model, scale, origin, height)
        if mask[:, [0, -1]].any() or mask[[0, -1], :].any():
            raise ValueError('clipped view')
        if canvas is not None:
            canvas.paste(picture, (336+plate.CW*i, y))
        masks.append(mask)
    a, b = masks
    score = (a & b).sum()/(a | b).sum()
    if score < .82:
        raise ValueError(f'mask IoU {score:.3f}')
    return score, scale / plate.SIZE


if __name__ == '__main__':
    image = Image.new('RGB', (plate.W, 2306), plate.BACK)
    plate.draw = ImageDraw.Draw(image)
    label = plate.label
    ink, sub, moss = plate.INK, plate.SUB, plate.MOSS
    label(44, 32, 'OROM   /   LR-064      +      STONE STUDY', 18, moss, True, 'SansMono')
    label(40, 67, 'Water & weather', 50, ink, True, 'Serif')
    label(44, 145, 'VIEW   /   MASK IoU', 17, sub, True, 'SansMono')
    label(370, 145, '01   NEAR', 17, sub, True, 'SansMono')
    label(798, 145, '02   FAR', 17, sub, True, 'SansMono')
    y = 182
    inv = json.loads((plate.PACK/'inventory.json').read_bytes())
    for name, asset in inv['assets'].items():
        models = [plate.mesh(asset['lod'][lod]['file']) for lod in ('near', 'far')]
        scores, height = [], 252
        for angle, eye in (('Bank', (.44,.47,.89)), ('Overhead', (0,1,.001)),
                           ('Front', (0,0,1)), ('Side', (1,0,0))):
            score, px = draw_pair(models, plate.normalize(eye), height, y,
                                  image if angle == 'Bank' else None)
            if angle == 'Bank':
                scale = px
            scores.append(score)
            print(name, angle, 'silhouette IoU', format(score, '.4f'))
        plate.draw.line((44, y, plate.W-44, y), fill='#c6cab8', width=2)
        title, note = asset['label'].split(' | ')
        label(44, y+20, title, 27, ink, True)
        label(45, y+63, note, 15, sub)
        label(45, y+99, f'{len(models[0][2]):,} → {len(models[1][2]):,} triangles', 17, moss, True, 'SansMono')
        label(45, y+130, f'View {scores[0]:.3f}  |  Min {min(scores):.3f}', 16, sub, False, 'SansMono')
        length = max(x for x in (.05, .10, .25, .5) if scale*x < 140)
        end = 45+round(scale*length)
        row = y+height-37
        plate.draw.line((45, row, end, row), fill=ink, width=2)
        for x in (45, end):
            plate.draw.line((x, row-4, x, row+4), fill=ink, width=2)
        label(end+12, row-11, f'{length:g} m', 16, sub, False, 'SansMono')
        y += height
    plate.draw.line((44, y, plate.W-44, y), fill='#c6cab8', width=2)
    label(44, y+19, 'Fixed lighting and scale within each pair. Minimum mask IoU across four views.', 20, ink, True)
    label(44, y+54, 'Software inspection of standalone GLBs. Neither a Godot capture nor a device performance test.', 18, sub)
    image.quantize(256, dither=Image.Dither.NONE).save(HERE/'plate.png')
