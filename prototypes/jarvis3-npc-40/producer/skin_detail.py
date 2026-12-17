"""Mesh-native regional albedo for the OROM fitted hm08 actor, no baked lighting.

Bind before seam splitting. Evaluate at export only: nothing is evaluated per
frame. Uses one normalized COLOR_0 channel; no texture, material or draw added.
The optional freshly shaved look belongs only on an explicitly chosen adult.
"""
import numpy as np


def skin_detail(x, t, f, w, *, adult_stubble=False, strength=1.0):
    """Return a GLB.mesh color callback for the exposed Face Neck Hands stream."""
    v = np.asarray(x, dtype=np.float64)
    if v.ndim != 2 or v.shape[1] != 3 or len(v) < 13380:
        raise ValueError("Expected fitted hm08 skin before UV seams were split")
    if not np.isfinite(strength) or not 0 <= strength <= 1.5:
        raise ValueError("Expected bounded facial albedo strength")
    # Distances relative to the model's actual neutral eyes and jaw. +Y up, +Z
    # forward. Stable across physical scales and export order; no scene lights.
    origin = v[[11465, 4847, 6826, 42]].mean(axis=0)
    half_width = (v[6803, 0] - v[19, 0]) * .5
    jaw = origin[1] - v[5296, 1]
    if min(half_width, jaw) <= 0:
        raise ValueError("Expected upright hm08 bind pose")
    scale = np.array([45. / half_width, 114. / jaw, 45. / half_width])
    local = (v - origin) * scale
    lip = local[[468, 495, 466], 1].mean()
    tip = local[5054, 1]

    def color(points, uv):
        xyz = (np.asarray(points, dtype=np.float64) - origin) * scale
        side, y, z = xyz.T
        x = np.abs(side)

        def smooth(a, b, v):
            u = np.clip((v - a) / (b - a), 0., 1.)
            return u * u * (3. - 2. * u)

        def spot(cx, cy, rx, ry):
            return np.exp(-.5 * (((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2))

        face = (smooth(-104., -48., z) * smooth(-138., -110., y)
                * smooth(96., 62., y) * smooth(77., 66., x))
        # Continuous space bands: seams at identical positions have equal colors.
        grain = (.48 * np.sin(1.81 * side + 1.41 * y + .72 * z)
                 + .32 * np.sin(2.51 * side - .93 * y + 1.27 * z)
                 + .20 * np.sin(.65 * side + 2.22 * y - 1.63 * z))
        mottling = (.5 * np.sin(.34 * side + .45 * y - .39 * z)
                    + .5 * np.cos(.58 * side - .28 * y + .17 * z))
        absorption = np.zeros_like(xyz)

        def pigment(mask, coefficients):
            absorption[:] += mask[:, None] * np.array(coefficients)

        # Vascular warmth varies from cheek to nose, lip and lid. Values are
        # optical densities in linear RGB, not sRGB paint or directional AO.
        cheek = spot(39., -33., 16., 14.) * (1. + .27 * mottling + .24 * grain)
        pigment(cheek, (.022, .162, .133))
        pigment(spot(5., tip, 11., 8.), (.012, .100, .087))
        pigment(spot(15., tip - 4., 5., 5.), (.033, .092, .083))
        pigment(spot(30., -8.5, 13., 4.6), (.105, .135, .105))
        pigment(spot(30., 3., 15., 5.), (.065, .098, .078))
        pigment(spot(17., -.7, 3.3, 3.1), (.012, .109, .091))
        pigment(spot(0., lip, 16., 4.6), (.022, .126, .116))
        pigment(spot(25., lip, 4., 3.7), (.075, .139, .128))
        pigment(spot(30., 25., 22., 18.) * (1. + .34 * mottling), (.012, .019, .034))
        pigment(.5 + .28 * grain + .22 * mottling, (.027, .038, .043))

        if adult_stubble:
            # Taper into sideburns and below the mandible. Leave the vermilion
            # and a narrow band around the mouth free of follicle color.
            cutoff = lip - 9. + 28. * smooth(19., 54., x) + 42. * smooth(53., 70., x)
            jawline = smooth(cutoff + 8., cutoff - 10., y)
            moustache = spot(12., lip + 11., 9., 4.3) * smooth(tip - 4., tip - 10., y)
            sideburns = spot(63., -12., 5.4, 24.)
            rim = ((x / 26.) ** 2 + ((y - lip) / 8.7) ** 2)
            stubble = np.maximum.reduce((jawline, moustache * .95, sideburns * .76))
            stubble *= smooth(.86, 1.52, rim) * smooth(-134., -105., y)
            # Modest local breakup only. This is shaved-jaw pigment, not fiber geometry.
            stubble *= 1 + .34 * grain + .15 * mottling
            pigment(stubble, (.275, .207, .153))

        return np.exp(-strength * absorption * face[:, None])

    return color

