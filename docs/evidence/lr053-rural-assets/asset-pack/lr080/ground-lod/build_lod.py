"""Optional far-only repair for Gagea, its existing spring patch, and honeysuckle."""
import argparse
from hashlib import sha256
import json
import math
from pathlib import Path
import sys

HERE = Path(__file__).resolve().parent
SHARED = HERE.parents[1]
sys.path.insert(0, str(SHARED))
sys.path.insert(0, str(SHARED/'lr061/riverside'))
from build import Mesh, TAU, add, at, radial
from grow import LEAF, cluster, lance, leaf, poppy, stem

BASE = 'bdf0be4a95eb6a95c1fbb5e8e80c29f03cfdd58c'
BASE_FOLDER = 'assets/rural/reference_pack_lr053/lr061/riverside'
BASE_INVENTORY = '7f878381c82dd23c2536aae8a47771e1700921e5'
PINS = {
    'gagea': ('7e3fe3aad438482f88ede2093e40a8f976b76855',
              'fd35b38b6909397e3042d0990f39e747245cabea', 260, 8000),
    'honeysuckle': ('ab6a66906f55811bb99740b756a744bad4daf9f5',
                    '7dbf08f5418d03408f43370d21a68210b9d44383', 700, 18800),
    'spring_patch': ('be8dbb30573529d5fe97460892779fbeaa15c6cd',
                     '32938b452550db80ec78d7306301924e97b7e03e', 680, 20000),
}


def gagea(m):
    # Keep all three width shoulders for the five bent leaves. The #64
    # one-section triangle cannot follow the convex rise or paired sides.
    for i in range(5):
        angle = 2.4*i
        root = (0., -.002, 0.)
        tip = add(root, radial(angle, .089+.012*i, .115-.014*i))
        lance(m, root, tip, .012, .012*.38, (0., .037, 0.), angle+1.57, '7A9545', LEAF)
    # No distant flowering simplification changes. Retain three stems and
    # six petal points per flower, at the reviewed locations, scale and colours.
    for j in range(3):
        a = 2.4*j+.51
        foot = radial(a, .015, -.002)
        top = radial(a, .084, .14+.039*math.sin(j*2.06))
        stem(m, foot, top, .003)
        for i in range(6):
            leaf(m, top, a+i*TAU/6, .036, .018-.006*(i % 2), .010,
                 ('F4C337', 'F9D45C')[i % 2], -.003, .21)


def spring_patch(m):
    # Bake the same palette, locations and exact transforms. Only the two
    # Gagea constituents get the corrected far geometry; poppy is unchanged.
    cluster(m, [(poppy, -.16, .053, 1.43, .94), (gagea, .162, .142, 0., .98),
                (gagea, .121, -.17, 2.46, 1.15)])


def honeysuckle(m):
    # In #64 the four-point tuft has no upper and lower silhouette shoulders.
    # Preserve its centers, widths and original paired flowers, with an
    # intermediate five-sided, two-latitude crown instead of the near seven.
    for j in range(5):
        a = j*2.39996+.33
        foot = radial(a, .059, -.007)
        knee = radial(a-.27, .39*.54, 1.06*.33)
        top = radial(a, .54*(.63+.26*math.sin(2.1*j)), 1.06*(1-.071*j))
        m.cane([foot, knee, top], [.022, .015, .006], 3, '805638')
        for k in range(2 if j == 4 else 3):
            twist = a+2.1*k
            root = at(knee, top, .23+.36*k)
            end = add(root, radial(twist, .19, .135+.063*math.cos(j+k)))
            stem(m, root, end, .007, '8C5643')
            color = ('527840', '65894B', '739D56')[(j+k) % 3]
            m.tuft(at(root, end, .49), (.174, .138, .149), color, j*3+k, 5,
                   rough=.18, hard=False)
            for sign in (-1, 1):
                leaf(m, end, twist+.59*sign, .059, .071, .024, 'EFE4AA', depth=.79)


def build(dest):
    records = {}
    for gen in (gagea, honeysuckle, spring_patch):
        key = gen.__name__
        near, far, tri, budget = PINS[key]
        mesh = Mesh(True)
        gen(mesh)
        stem_name = key+'_repaired_far'
        raw, lo, hi = mesh.export(stem_name)
        if len(raw) > budget or len(mesh.triangles) > tri:
            raise ValueError(f'Budget exceeded: {key}')
        name = stem_name+'.glb'
        (dest/name).write_bytes(raw)
        records[key] = {
            'source_near': {'file': f'{BASE_FOLDER}/{key}_near.glb', 'git_blob': near},
            'source_far': {'file': f'{BASE_FOLDER}/{key}_far.glb', 'git_blob': far},
            'far': {'file': name, 'bytes': len(raw), 'sha256': sha256(raw).hexdigest(),
                    'triangles': len(mesh.triangles), 'triangle_cap': tri, 'byte_cap': budget,
                    'vertices': len(mesh.vertices), 'material_slots': 1,
                    'min_m': [round(v, 5) for v in lo], 'max_m': [round(v, 5) for v in hi]},
        }
    manifest = {
        'base': BASE, 'replacement_tier': 'far', 'units': 'metres', 'up': '+Y',
        'license': 'CC0-1.0', 'source_inventory_blob': BASE_INVENTORY,
        'source': 'docs/evidence/lr053-rural-assets/asset-pack/lr080/ground-lod/build_lod.py',
        'assets': records,
    }
    (dest/'inventory.json').write_text(json.dumps(manifest, indent=2)+'\n', encoding='utf-8')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('output', type=Path)
    out = parser.parse_args().output
    out.mkdir(parents=True, exist_ok=True)
    if any(out.iterdir()):
        parser.error('choose an empty output directory')
    build(out)
