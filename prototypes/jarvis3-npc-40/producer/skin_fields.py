"""Original procedural material data, authored in 3-D on the fitted hm08 face.

Returns linear PBR fields for an offline material compiler; reads no pictures.
The UV coordinates only assign surface samples to the target skin atlas.
"""
import numpy as np


def _samples(p, uv, f, size):
    """Rasterize local bind position and a footprint estimate at atlas texel centers."""
    width, height = size
    pos = p[f[:, :, 0]]
    tex = uv[f[:, :, 1]] * np.array(size) - .5
    use = ((np.abs(pos[:, :, 0]) < 80) & (pos[:, :, 1] > -136)
           & (pos[:, :, 1] < 85) & (pos[:, :, 2] > -101)).any(axis=1)
    pos, tex = pos[use], tex[use]
    lo = np.maximum(0, np.ceil(tex.min(axis=1)).astype(np.int32))
    hi = np.minimum([width-1, height-1], np.floor(tex.max(axis=1)).astype(np.int32))
    delta = tex[:, 1:] - tex[:, :1]
    area = np.linalg.det(delta)
    xyz = pos[:, 1:] - pos[:, :1]
    surface = np.linalg.norm(np.cross(xyz[:, 0], xyz[:, 1]), axis=1)
    footprint = np.sqrt(surface / np.maximum(abs(area), 1e-8))
    out = []
    # Chunk small triangles: no full-atlas geometry buffer or runtime data.
    for start in range(0, len(tex), 256):
        ix = np.arange(start, min(start + 256, len(tex)))
        ix = ix[(np.abs(area[ix]) > 1e-8) & (hi[ix] >= lo[ix]).all(axis=1)]
        if not len(ix):
            continue
        span = hi[ix] - lo[ix] + 1
        count = np.prod(span, axis=1)
        if count.sum() > 4000000:
            raise ValueError("Unexpected facial UV chart size")
        q = np.repeat(ix, count)
        shift = np.arange(len(q)) - np.repeat(np.cumsum(count)-count, count)
        stride = np.repeat(span[:, 0], count)
        sx = lo[q, 0] + shift % stride
        sy = lo[q, 1] + shift // stride
        dx, dy = sx - tex[q, 0, 0], sy - tex[q, 0, 1]
        a = (dx*delta[q, 1, 1] - dy*delta[q, 1, 0]) / area[q]
        b = (dy*delta[q, 0, 0] - dx*delta[q, 0, 1]) / area[q]
        inside = (a >= 0) & (b >= 0) & (a+b <= 1)
        k = q[inside]
        points = pos[k, 0] + a[inside, None]*xyz[k, 0] + b[inside, None]*xyz[k, 1]
        out.append(np.column_stack((sx[inside], sy[inside], points, footprint[k])))
    if not out:
        raise ValueError("No facial surface samples")
    return np.vstack(out).T


def _grains(u, v, texel, seed, pitch, rx, ry, fall):
    """Jittered follicles on a curved chart with a minimum projected footprint."""
    rng = np.random.Generator(np.random.PCG64(seed))
    lut = rng.random((256, 256, 4))
    ix, iy = np.floor(u/pitch).astype(int), np.floor(v/pitch).astype(int)
    # Gaussian integration approximates area filtering under minification.
    radius2 = (np.maximum(.15, texel) / np.sqrt(12.))**2
    sx2, sy2 = rx*rx + radius2, ry*ry + radius2
    total = np.zeros_like(u)
    for i in (-1, 0, 1):
        for j in (-1, 0, 1):
            coeff = lut[(ix+i) % 256, (iy+j) % 256]
            a = u - pitch * (ix+i + .05 + .90*coeff[:, 0])
            b = v - pitch * (iy+j + .05 + .90*coeff[:, 1])
            a += b*(fall + .52*(coeff[:, 2]-.5))
            total += (.2 + coeff[:, 3]) * np.exp(-.5 * (a*a/sx2 + b*b/sy2))
    return total * rx * ry / np.sqrt(sx2 * sy2)


def skin_fields(x, t, f, w, *, size=(1024, 1536), adult_stubble=False, seed=1121):
    """Linear pigment multiplier (RGB), absolute roughness and micro-occlusion."""
    width, height = size
    if not 32 <= width <= 4096 or not 32 <= height <= 4096:
        raise ValueError("Invalid material size")
    vertices = np.asarray(x, dtype=np.float64)
    origin = vertices[[11465, 4847, 6826, 42]].mean(axis=0)
    eye_width = vertices[6803, 0] - vertices[19, 0]
    jaw = origin[1] - vertices[5296, 1]
    if min(eye_width, jaw) <= 0:
        raise ValueError("Expected an upright hm08 bind pose")
    local = (vertices - origin) * [90./eye_width, 114./jaw, 90./eye_width]
    lip = local[[468, 495, 466], 1].mean()
    tip = local[5054, 1]
    col, row, side, y, z, texel = _samples(local, t, f, size)
    x = np.abs(side)
    ix = (row.astype(int), col.astype(int))

    def smooth(a, b, s):
        v = np.clip((s-a)/(b-a), 0., 1.)
        return v*v*(3-2*v)

    def spot(mx, my, sx, sy):
        return np.exp(-.5*(((x-mx)/sx)**2 + ((y-my)/sy)**2))

    mask = (smooth(-96., -52., z) * smooth(-132., -108., y)
            * smooth(83., 57., y) * smooth(76., 65., x))
    u = 72. * np.arctan2(side, z+72.)
    v = y + .09*z
    cheek = spot(39., -33., 19., 15.)
    tzone = np.maximum(spot(0., tip + 15., 17., 22.), spot(0., 35., 34., 24.))
    bare_lip = ((x / 26.)**2 + ((y-lip)/8.)**2)
    bare_eye = (((x-31.) / 16.)**2 + (y/6.5)**2)
    clear = smooth(.93, 1.57, bare_lip) * smooth(.84, 1.48, bare_eye)
    porous = mask * clear
    pores = _grains(u, v, texel, seed, .93, .090, .091, 0.) * porous
    small = _grains(u, v, texel, seed+1, 3.6, .32, .28, .03)
    speckle = small * porous * (.15 + cheek + .25*tzone)
    variation = (.36*np.sin(.97*u + 1.8*v) + .32*np.cos(.73*u - 2.61*v)
                 + .32*np.sin(2.5*u + .87*v + .3*z))
    grain = (.64 + .36*variation) * porous
    stubble = np.zeros_like(x)
    if adult_stubble:
        line = lip - 8 + 28*smooth(19., 56., x) + 40*smooth(53., 70., x)
        line += 2.3*np.sin(.22*u) + np.cos(.47*u)
        beard = np.maximum.reduce((smooth(line+8., line-8., y), .8*spot(63., -14., 6., 25.),
                                   spot(11., lip+11., 11., 5.) * smooth(tip-2., tip-10., y)))
        # Keep whiskers clear of the nose and the vermilion border.
        beard *= np.maximum(smooth(18., 28., x), smooth(tip-6., tip-13., y))
        beard *= porous * smooth(-127., -107., y) * smooth(1.12, 1.74, bare_lip)
        stubble = beard * _grains(u, v, texel, seed+2, 1.18, .106, .20, -.35*np.tanh(u/19.))
    density = (stubble[:, None] * [1.73, 1.48, 1.31] + pores[:, None] * [.39, .48, .46]
               + speckle[:, None] * [.10, .30, .26] + grain[:, None] * [.014, .022, .019])
    fields = {"pigment": np.ones((height, width, 3), dtype=np.float32),
              "roughness": np.full((height, width), .54, dtype=np.float32),
              "occlusion": np.ones((height, width), dtype=np.float32)}
    fields["pigment"][ix] = np.exp(-density)
    fields["roughness"][ix] = np.clip(.54 + mask*(.07*cheek - .086*tzone + .037*variation)
                                      + .092*stubble + .16*pores, .35, .77)
    fields["occlusion"][ix] = np.exp(-.22*stubble - .36*pores)
    return fields

