"""Original Astra G wheel geometry in millimetres, exported in metres.

Dimensional reference (five-door tracks, p. 2)
https://dixi-car.pl/doc/opel-astra-classic-dane.pdf
Family alloy reference, 6Jx15 ET49 4x100 option ST, N29 style
https://www.opel-infos.de/modelle/astra_g5t.html
https://www.opel-infos.de/media/images/modelle/astra_g/raeder/astra_g_N29.jpg

These are visual references only. No photo pixels or external meshes used.
Used-car fitment study, not a claim of 2007 Polish factory availability.
Tyre is a generic 195/60 R15 profile using the 300 mm running radius.
Brake detail and all casting cross-sections are visual estimates.
"""
from math import cos, sin, tau
import bpy
import bmesh


def polar(x, r, a):
    return (x, r * cos(a), r * sin(a))


def rotate(x, r, offset, a):
    return (x, r * cos(a) - offset * sin(a), r * sin(a) + offset * cos(a))


class Skin:
    def __init__(self, materials):
        self.vertices = []
        self.faces = []
        self.props = []
        self.materials = materials

    def row(self, points):
        first = len(self.vertices)
        self.vertices.extend(points)
        return list(range(first, len(self.vertices)))

    def patch(self, indices, mat, smooth=True):
        self.faces.append(indices)
        self.props.append((mat, smooth))

    def bridge(self, rows, mat, smooth=True, wrap=True):
        for prev, nxt in zip(rows, rows[1:]):
            assert len(prev) == len(nxt)
            for j in range(0 if wrap else 1, len(prev)):
                self.patch([prev[j-1], prev[j], nxt[j], nxt[j-1]], mat, smooth)

    def lathe(self, profile, mat, count=72, center=(0, 0), cap=False, smooth=True):
        rows = [self.row((x, y + center[0], z + center[1])
                         for x, y, z in (polar(q, r, tau*i/count) for i in range(count)))
                for q, r in profile]
        self.bridge(rows, mat, smooth)
        if cap:
            self.patch(rows[0][::-1], mat, False)
            self.patch(rows[-1], mat, False)

    def bake(self, name):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([tuple(c*.001 for c in v) for v in self.vertices], [], self.faces)
        keys = list(dict.fromkeys(mat for mat, _ in self.props))
        for key in keys:
            mesh.materials.append(self.materials[key])
        for f, (mat, smooth) in zip(mesh.polygons, self.props):
            f.material_index, f.use_smooth = keys.index(mat), smooth
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=.000001)
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        bm.to_mesh(mesh)
        bm.free()
        mesh.update()
        return mesh


def sidewall(m):
    # Moulded size designation. Stroke coordinates are millimetres in the
    # sidewall's tangent plane, wrapped round the loaded profile.
    glyphs = {
        '1': [(1, 7), (4, 11), (4, 0)],
        '9': [(1, 0), (5, 0), (7, 2), (7, 9), (5, 11), (2, 11),
              (0, 9), (0, 7), (2, 5), (7, 5)],
        '5': [(7, 11), (0, 11), (0, 6), (5, 6), (7, 4), (7, 2),
              (5, 0), (0, 0)],
        '6': [(6, 11), (2, 11), (0, 9), (0, 2), (2, 0), (5, 0),
              (7, 2), (7, 4), (5, 6), (0, 6)],
        '0': [(0, 2), (0, 9), (2, 11), (5, 11), (7, 9), (7, 2),
              (5, 0), (2, 0), (0, 2)],
        'R': [(0, 0), (0, 11), (5, 11), (7, 9), (7, 7), (5, 5),
              (0, 5), (3, 5), (7, 0)],
        '/': [(0, 0), (6, 11)]
    }
    for j, ch in enumerate('195/60 R15'):
        path = glyphs.get(ch, [])
        for (x0, y0), (x1, y1) in zip(path, path[1:]):
            dx, dy = x1 - x0, y1 - y0
            length = (dx*dx + dy*dy)**.5
            rows = []
            for x, y in ((x0, y0), (x1, y1)):
                profile = []
                for w, h in ((-1.25, -1), (-.7, .68), (.7, .68), (1.25, -1)):
                    r = 237 + y + w*dx/length
                    a = tau/4 - (11*j - 53 + x - w*dy/length) / 243
                    profile.append(polar(97.4 - abs(r-241)*.08 + h, r, a))
                rows.append(m.row(profile))
            m.bridge(rows, 'Wall', smooth=False, wrap=False)
            m.patch(rows[0], 'Wall', False)
            m.patch(rows[-1][::-1], 'Wall', False)


def tyre(m):
    sidewall(m)
    # Rounded shoulders, bead seat, raised sidewall witness ribs, recessed tread bed.
    side = [(0, 294), (57, 293), (72, 291), (80, 287),
            (88, 279), (92, 270), (93, 266), (94.1, 265.4),
            (94.2, 264.5), (93.6, 264), (96.5, 252), (97.5, 241),
            (97, 233), (96, 227), (96.3, 226), (96.1, 225), (95.4, 224),
            (92, 211), (91, 205), (90, 201), (84, 195), (80, 193)]
    m.lathe(side + [(x, 180) for x in (80, -80)] +
            [(-x, r) for x, r in side[::-1]], 'Wall', 72)

    # Stagger each tread lane. Shoulders curl down the outside of the carcass.
    for lane in range(-2, 3):
        hand = -1 if lane < 0 else 1
        profile = [
            [(-12, 300), (0, 300), (12, 300)],
            [(17, 300), (29, 299.8), (41, 299)],
            [(47, 298.5), (69, 296.5), (81, 292), (89, 282)]
        ][abs(lane)]
        count = 56
        for i in range(count):
            phase = tau * (i + lane*.37) / count
            rows = []
            for x, r in profile:
                a = phase + .0012 * abs(x)
                b = a + (.094 if x > 68 else .100)
                rows.append(m.row([polar(hand*x, r-9, a-.003),
                                   polar(hand*x, r-.85, a),
                                   polar(hand*x, r, a+.004),
                                   polar(hand*x, r, b-.004),
                                   polar(hand*x, r-.85, b),
                                   polar(hand*x, r-9, b+.003)]))
            m.bridge(rows, 'Tread', wrap=False, smooth=False)
            m.patch(rows[0], 'Tread', False)
            m.patch(rows[-1][::-1], 'Tread', False)


def sector(radius_in, radius_out, n, half_angle, center):
    # A closed annular sector perimeter running around an aperture.
    lo, hi = center - half_angle, center + half_angle
    for i in range(n):
        yield radius_in, hi - (hi-lo)*i/n
    for i in range(6):
        yield radius_in + (radius_out-radius_in)*i/6, lo
    for i in range(n):
        yield radius_out, lo + (hi-lo)*i/n
    for i in range(6):
        yield radius_out - (radius_out-radius_in)*i/6, hi


def alloy(m):
    # Machined rolled lip and drop centre, with painted barrel.
    m.lathe([(81, 181), (82, 184), (84, 185), (87, 186), (88, 188),
             (88, 193), (86, 195), (81, 196), (75, 190), (54, 190), (37, 177),
             (23, 174), (-53, 183), (-77, 190), (-84, 196), (-88, 195),
             (-88, 186), (-85, 182), (-63, 178), (24, 165), (42, 168),
             (51, 176), (58, 181)], 'Alloy', 80)
    # The five cast windows define the spokes between them. Apply a rounded
    # rectangular taper from a common hub to the inner face of the lip.
    for i in range(5):
        a = tau*i/5
        edges = list(sector(70, 181, 16, tau/10, a))
        outer = []
        inner = []
        bevel = []
        for r, t in edges:
            s = (r - 70)/111
            d = (t - a)/(tau/10)
            outer.append(polar(74 + 7*s + 6*sin(s*3.14159), r, t))
            # Pull corners inward, gradually widening the opening near the rim.
            b = (s-.5)*2
            cr = 139 + b*(35 - 11*d*d)
            width = 43 + 12*b - 8*b*b
            inner.append(rotate(81, cr, d*width, a))
            bevel.append(rotate(83, cr + b*3, d*(width+3), a))

        def back(points, x):
            return [(x, y, z) for _, y, z in points]

        m.bridge([m.row(points) for points in
                  (outer, bevel, inner, back(inner, 76), back(inner, 62),
                   back(bevel, 58), back(outer, 58))], 'Alloy')

    # Four recessed sockets on the PCD, hex fasteners and conical seats.
    for i in range(4):
        a = tau*i/4
        edges = list(sector(29, 70, 20, tau/8, a))
        def socket(x, radius):
            return m.row(rotate(x, 50 + radius*cos(tau*j/len(edges)+tau*16/52),
                                radius*sin(tau*j/len(edges)+tau*16/52), a)
                         for j in range(len(edges)))

        m.bridge([m.row(polar(74, r, t) for r, t in edges),
                  socket(73, 18), socket(71, 15), socket(65, 13),
                  socket(58, 12), m.row(polar(58, r, t) for r, t in edges)], 'Alloy')
        center = polar(0, 50, a)[1:]
        m.lathe([(52, 13), (59, 12), (62, 10)], 'Socket', 20, center, True)
        m.lathe([(61, 9.8), (69, 9.8), (70.3, 8.5)], 'Bolt', 6, center, True, False)

    m.lathe([(47, 66), (58, 66)], 'Socket', cap=True)
    m.lathe([(56, 29), (74, 29), (74.8, 28)], 'Socket', 80, cap=True)
    m.lathe([(73, 27), (75, 27), (76.5, 25), (77.5, 20)], 'Alloy', 56, cap=True)
    m.lathe([(77, 16), (78.8, 16), (79, 15), (78.8, 14), (77, 14)], 'Bolt', 48)
    # Valve stem in one window.
    m.lathe([(55, 5), (84, 4), (86, 3), (91, 3)], 'Wall', 10, (177, 0), True)


def brake(m, front):
    if front:
        m.lathe([(-4, 73), (-4, 126), (-3, 128), (18, 128), (19, 126),
                 (19, 73), (23, 70), (46, 69), (49, 67), (49, 20),
                 (-4, 20), (-4, 73)], 'Rotor', 56)
        for r in (83, 114, 122):
            m.lathe([(18, r), (19.1, r), (19.1, r+.6), (18, r+.6)], 'Wear', 56)
    else:
        m.lathe([(-42, 112), (-39, 117), (-36, 118), (-32, 117),
                 (-29, 115), (28, 115), (33, 112), (41, 90), (48, 69)], 'Iron', cap=True)


def caliper(m):
    rows = []
    for i in range(13):
        a = (i-6)*.078
        k = max(0, abs(i-6)-4)**2*2
        rows.append(m.row(polar(x, r, a) for x, r in
                          [(25, 85+k), (39, 85+k), (44, 90+k), (44, 119-k),
                           (38, 137-k), (33, 140-k), (-21, 140-k), (-26, 136-k),
                           (-26, 90+k), (-18, 86+k), (-9, 86+k), (-9, 130),
                           (23, 130)]))
    m.bridge(rows, 'Iron')
    m.patch(rows[0], 'Iron', False)
    m.patch(rows[-1][::-1], 'Iron', False)
    for offset in (-33, 33):
        m.lathe([(41, 7), (46, 7)], 'Bolt', 6, (101, offset), True, False)


def build():
    materials = {}
    for key, color, metal, roughness in [
            ('Wall', (.022, .021, .020), 0, .68),
            ('Tread', (.028, .026, .024), 0, .81),
            ('Alloy', (.51, .49, .455), .72, .29),
            ('Socket', (.038, .034, .029), .57, .49),
            ('Bolt', (.21, .2, .187), .83, .30),
            ('Rotor', (.28, .25, .225), .72, .43),
            ('Wear', (.19, .17, .16), .69, .50),
            ('Iron', (.114, .094, .076), .47, .68)]:
        mat = bpy.data.materials.new('AstraWheel' + key)
        mat.use_nodes = True
        bsdf = mat.node_tree.nodes.get('Principled BSDF')
        mat.diffuse_color = bsdf.inputs['Base Color'].default_value = (*color, 1)
        bsdf.inputs['Metallic'].default_value = metal
        bsdf.inputs['Roughness'].default_value = roughness
        materials[key] = mat

    def make(name, generator, *args):
        m = Skin(materials)
        generator(m, *args)
        return m.bake(name)

    rolling = [make('Rubber195', tyre), make('Cast15', alloy)]
    cal = make('Carrier', caliper)

    def add(name, mesh, position, negative_x, parent=None):
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        obj.parent = parent
        obj.location = position
        if negative_x and mesh:
            obj.rotation_euler.z = tau/2
        return obj

    for front, y, half_track in [(True, -1.266, .742), (False, 1.340, .730)]:
        disc = make('Disc' if front else 'Drum', brake, front)
        for negative_x in (True, False):
            suffix = ('F' if front else 'R') + ('R' if negative_x else 'L')
            pivot = (-half_track if negative_x else half_track, y, .30)
            hub = add('Wheel'+suffix, None, pivot, negative_x)
            for mesh in rolling + [disc]:
                add(mesh.name+suffix, mesh, (0, 0, 0), negative_x, hub)
            if front:
                carrier = add('Brake'+suffix, cal, pivot, negative_x)
                if negative_x:
                    carrier.rotation_euler.x = tau/2
