"""Orthographic GLB readback with sRGB filtering and matched cameras. Optional."""
import numpy as np
from PIL import Image, ImageDraw, ImageFont

BG = '#F5F3EB'
INK = '#193D33'
SUB = '#626E67'
MOSS = '#698038'
N = 2
WIDTH, HEIGHT = 420, 300
VIEWS = ((.48, .58, .86), (-.80, .45, .70), (.91, .28, -.42), (.27, 1.1, -.32))


def unit(v):
    return np.array(v)/np.linalg.norm(v)


def sample(texels, uv):
    # glTF UV origin at upper left. Decode to linear *before* bilinear filtering.
    xy = uv*256-.5
    i = np.floor(xy).astype(int)
    x, y = i.T
    fx, fy = (xy-i).T
    a = texels[y, x] + fx[:, None]*(texels[y, x+1]-texels[y, x])
    b = texels[y+1, x] + fx[:, None]*(texels[y+1, x+1]-texels[y+1, x])
    return a+fy[:, None]*(b-a)


def project(model, texels, camera, origin, scale):
    positions, normals, uvs, faces = map(np.array, model)
    coords = positions @ camera*scale+origin
    light = .52+.62*np.maximum(0, normals @ unit([-.44, 1, .62]))
    depth = np.full((N*HEIGHT, N*WIDTH), -np.inf)
    canvas = Image.new('RGB', (N*WIDTH, N*HEIGHT), BG)
    draw = ImageDraw.Draw(canvas)
    shadow = positions-positions[:, 1:2]*np.array([-.12, 1., .064])
    projected = np.rint(shadow @ camera*scale+origin).astype(int)
    for tri in faces:
        draw.polygon(projected[tri, :2].flatten().tolist(), fill='#DFDFD1')
    rgb = np.array(canvas)
    for tri in faces:
        a, b, c = coords[tri]
        d, e = b-a, c-a
        det = d[0]*e[1]-d[1]*e[0]
        if det >= -1e-8:
            continue
        l, t = np.maximum(0, np.floor(coords[tri, :2].min(axis=0))).astype(int)
        r, bot = np.minimum((N*WIDTH, N*HEIGHT), np.ceil(coords[tri, :2].max(axis=0))).astype(int)
        yy, xx = np.ogrid[t:bot, l:r]
        xx, yy = xx+.5-a[0], yy+.5-a[1]
        u, v = (xx*e[1]-yy*e[0])/det, (yy*d[0]-xx*d[1])/det
        z = a[2]+u*d[2]+v*e[2]
        patch = depth[t:bot, l:r]
        keep = (u >= 0) & (v >= 0) & (u+v <= 1) & (z > patch)
        if not keep.any():
            continue
        patch[keep] = z[keep]
        weights = np.stack((1-u[keep]-v[keep], u[keep], v[keep]), axis=1)
        linear = sample(texels, weights @ uvs[tri])*(weights @ light[tri])[:, None]
        srgb = np.where(linear <= .0031308, 12.92*linear, 1.055*linear**(1/2.4)-.055)
        rgb[t:bot, l:r][keep] = np.clip(255*srgb+.5, 0, 255)
    return rgb, np.isfinite(depth)


def render(models, pixels, filename):
    atlas = Image.frombytes('RGB', (256, 256), pixels)
    srgb = np.array(atlas)/255
    linear = np.where(srgb <= .04045, srgb/12.92, ((srgb+.055)/1.055)**2.4)
    proof = Image.new('RGB', (1220, 1565), BG)
    draw = ImageDraw.Draw(proof)

    def text(x, y, title, size, color=INK, face='Sans-Bold'):
        font = ImageFont.truetype('DejaVu'+face+'.ttf', size)
        draw.text((x, y), title, fill=color, font=font)

    text(43, 28, 'OROM    /    LR-066                                  FIELD ATLAS  01    ·    256 × 256',
         19, MOSS, 'SansMono-Bold')
    text(40, 64, 'One palette, four surfaces', 48, face='Serif-Bold')
    for x, label in ((44, '112 × 112   CORE'), (358, '01    NEAR'), (783, '02    FAR')):
        text(x, 147, label, 17, SUB, 'SansMono-Bold')
    titles = ['River stone', 'Cut timber', 'Leaf fan', 'Woven tub']
    top = 184
    for n, (key, pair) in enumerate(models.items()):
        draw.line((44, top, 1176, top), fill='#C6CAB8', width=2)
        x, y = 128*(n % 2)+8, 128*(n//2)+8
        proof.paste(atlas.crop((x, y, x+112, y+112)), (45, top+37))
        text(44, top+165, titles[n], 28)
        text(44, top+213, f'{len(pair[0][3])} → {len(pair[1][3])} tri', 18, MOSS, 'SansMono-Bold')
        scores, errors = [], []
        for view, direction in enumerate(VIEWS):
            eye = unit(direction)
            right = unit(np.cross([0, 1, 0], eye))
            camera = np.array([right, -np.cross(eye, right), eye]).T
            combined = np.concatenate([mesh[0] for mesh in pair]) @ camera
            mid = (combined.min(axis=0)+combined.max(axis=0))*.5
            scale = N*min((WIDTH-61)/np.ptp(combined[:, 0]), (HEIGHT-60)/np.ptp(combined[:, 1]))
            origin = np.array([WIDTH/2, HEIGHT/2, 0])*N-mid*scale
            comparisons = []
            for tier, mesh in enumerate(pair):
                rgb, mask = project(mesh, linear, camera, origin, scale)
                if (mask[:, [0, -1]].any() or mask[[0, -1], :].any()):
                    raise ValueError('clipped silhouette: '+key)
                comparisons.append((rgb, mask))
                if view == 0:
                    thumb = Image.fromarray(rgb).resize((WIDTH, HEIGHT), Image.Resampling.LANCZOS)
                    proof.paste(thumb, (334+WIDTH*tier, top+7))
            (ca, ma), (cb, mb) = comparisons
            shared = ma & mb
            scores.append(shared.sum()/(ma | mb).sum())
            errors.append(np.abs(ca[shared].astype(float)-cb[shared]).mean()/255)
        print(key, 'IoU', *(f'{s:.3f}' for s in scores), 'sRGB MAE', *(f'{s:.3f}' for s in errors))
        if min(scores) < .76 or max(errors) > .18:
            raise ValueError('pair differs too much: '+key)
        text(44, top+243, f'Min. IoU   {min(scores):.3f}', 16, SUB, 'SansMono')
        top += 317
    draw.line((44, top, 1176, top), fill='#C6CAB8', width=2)
    text(44, top+23, 'Bilinear sampling of the embedded atlas. Cameras and scale match within each row.', 18)
    text(44, top+54, 'Four viewing directions per pair. Orthographic software proof, not an engine frame.', 17, SUB, 'Sans')
    proof.quantize(256, dither=Image.Dither.NONE).save(filename)

