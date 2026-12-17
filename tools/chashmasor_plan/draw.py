"""Draw the OROM civic atlas from native Godot coordinates in the phone's X/Z projection.
Not a render of the game. No network assets, bitmaps or manually placed substitute buildings.
The script writes Bézier outlines of type so Tajik text travels reliably in the SVG.
"""

import math
import json
import html
import hashlib
import sys
from pathlib import Path
from xml.etree import ElementTree

root = Path(sys.argv[1])
here = Path(__file__).resolve().parent
source = json.loads((root / "source.json").read_text(encoding="utf8"))
data = source["town"]
phone = source["phone"]
dest = phone["destinations"]
town = data["site"]
c = data["constants"]
p = {point["kind"]: point for point in data["places"] if "kind" in point}
assert all(k in p for k in ["school", "public_reception", "hospital", "pharmacy", "shop", "bazaar"])
assert len(town["homes"]) == 3
assert (
    phone["positive_x"][0] > 0
    and phone["positive_x"][1] == 0
    and phone["positive_z"][0] == 0
    and phone["positive_z"][1] > 0
)
assert len(dest) == 6
for k, d in dest.items():
    assert (
        d["points"][0] == town["center"]
        and d["points"][-1] == p[k]["entrance"]
        and d["label"] == p[k]["name"]
    )
    assert abs(sum(math.dist(a, b) for a, b in zip(d["points"], d["points"][1:])) - d["distance"]) < 0.005
assert c["CHASHMASOR_STREETS"][2]["points"][-1] == next(
    r["points"][-1] for r in data["roads"] if r["id"] == "meadow"
)
W, H = 1260, 1704
fr = (30, 183, 1200, 1376)
S = 11.4
X0 = town["center"][0]
Z0 = 1468.0


def xy(x, z):
    return W / 2 + (x - X0) * S, fr[1] + (z - Z0) * S


bg = "#FCF9EE"
land = "#E8E9D9"
ink = "#183B37"
road = "#FFFAE9"
roadborder = "#ADA48A"
ped = "#935132"
dark = {
    "hospital": "#9B3850",
    "pharmacy": "#0E6958",
    "shop": "#8A471B",
    "school": "#125769",
    "public_reception": "#2C4F89",
    "home": "#795A47",
    "service": "#4B514C",
    "bazaar": "#953C24",
}
base = {
    "hospital": "#D58791",
    "pharmacy": "#62A88D",
    "shop": "#D9954C",
    "school": "#6EA4AB",
    "public_reception": "#819CCA",
    "home": "#C89770",
    "service": "#9F9E7B",
    "bazaar": "#DC7040",
}
dark.update(bus="#395765", parking="#395765", garden="#41633B", fountain="#2B646D")
out = []
emit = out.append


def n(x):
    if abs(x) < 0.005:
        return "0"
    return ("%.2f" % x).rstrip("0").rstrip(".")


def pts(q):
    return " ".join(n(x) + "," + n(y) for x, y in q)


def poly(q, f, attrs=""):
    emit(f'<polygon points="{pts(q)}" fill="{f}" {attrs}/>')


def line(q, f, w, attrs=""):
    emit(f'<polyline points="{pts(q)}" fill="none" stroke="{f}" stroke-width="{n(w)}" {attrs}/>')


def world(q, f, w, attrs=""):
    line([xy(*v) for v in q], f, w, attrs)


def rect(x, y, w, h, f, r=0, attrs=""):
    emit(f'<rect x="{n(x)}" y="{n(y)}" width="{n(w)}" height="{n(h)}" fill="{f}" rx="{n(r)}" {attrs}/>')


def disc(x, y, r, f, attrs=""):
    emit(f'<circle cx="{n(x)}" cy="{n(y)}" r="{n(r)}" fill="{f}" {attrs}/>')


def group(title, x=0, y=0, attrs=""):
    emit(f'<g transform="translate({n(x)} {n(y)})" {attrs}><title>{html.escape(title)}</title>')


def end():
    emit("</g>")


# Each fixed caption is complete outlined artwork, not font files or glyphs.
# If an in-game location is renamed, supply its new caption before publishing.
art = json.loads((here / "lettering.json").read_text(encoding="utf8"))
labels = []


def label(x, y, text, size, color=ink, anchor="middle", halo=0, hcol=bg):
    if text not in art:
        raise ValueError("Outline the new caption: " + text)
    item = art[text]
    assert item["size"] == size, "Update outlined caption metrics: " + text
    width = item["width"]
    x = x - ({"left": 0, "right": 1, "middle": 0.5}[anchor]) * width
    labels.append(
        [text, round(x, 1), round(y - size * 0.8, 1), round(x + width, 1), round(y + size * 0.2, 1)]
    )
    d = item["d"]
    group(text, x, y)
    if halo:
        emit(f'<path d="{d}" fill="{hcol}" stroke="{hcol}" stroke-width="{halo * 2}"/>')
    emit(f'<path fill="{color}" d="{d}"/>')
    end()


def icon(x, y, k, r=34, back=None):
    group(
        {
            "hospital": "Беморхона",
            "pharmacy": "Дорухона",
            "school": "Мактаб",
            "public_reception": "Милитсия",
            "shop": "Мағоза",
            "service": "Устохона ва чойхона",
            "home": "Хона",
            "bus": "Истгоҳ",
            "parking": "Таваққуфгоҳ",
        }.get(k, k),
        x,
        y,
    )
    disc(0, 3, r + 3, "#334033", 'opacity=".15"')
    disc(0, 0, r + 3, bg)
    disc(0, 0, r, back or dark[k])
    emit(f'<g transform="scale({n(r / 36)})" stroke="{bg}" fill="none" stroke-width="3.8">')
    if k == "hospital":
        emit(f'<path d="M-6 -19H6V-6H19V6H6V19H-6V6H-19V-6H-6Z" fill="{bg}" stroke="none"/>')
    if k == "pharmacy":
        emit(
            f'<path d="M-10 -5 L0 -16 A11 11 0 0 1 16 0 L0 16 A11 11 0 0 1 -16 0 Z M-8 -8 L8 8"/><path d="M-8 -8 L8 8 L0 16 A11 11 0 0 1 -16 0Z" fill="{bg}"/>'
        )
    if k == "school":
        emit(
            '<path d="M0 -12 Q-9 -18 -21 -15 V13 Q-10 10 0 16 Q10 10 21 13 V-15 Q9 -18 0 -12 V16M-15 -6L-7 -5M7 -5L15 -6"/>'
        )
    if k == "public_reception":
        emit(
            f'<path d="M0 -21 Q8 -16 18 -15 V-3 Q18 13 0 22 Q-18 13 -18 -3 V-15 Q-8 -16 0 -21Z"/><path d="M0 -11 L3 -4 10 -4 5 1 6 9 0 5 -6 9 -5 1 -10 -4 -3 -4Z" fill="{bg}" stroke="none"/>'
        )
    if k == "shop":
        emit('<path d="M-16 -9 H16 L19 17 H-19Z M-8 -5V-12A8 8 0 0 1 8 -12V-5 M-5 4L-1 8 7 0"/>')
    if k == "home":
        emit('<path d="M-20 0 L0 -18 20 0 M-14 -4V16H-5V4H5V16H14V-4" stroke-width="4.5"/>')
    if k == "service":
        emit(
            '<path d="M-18 -5 H10 Q12 11 0 14H-7Q-18 11 -18 -5Z M10 -3Q21 -6 20 1Q20 9 7 8 M-18 18H15 M-10 -12 Q-15 -17 -10 -21 M1 -12 Q-4 -17 1 -21"/>'
        )
    if k == "bus":
        emit(
            '<rect x="-15" y="-19" width="30" height="33" rx="5"/><path d="M-15 1H15M-10 15V20M10 15V20M-6 -13H6 M-9 7H-8 M8 7H9" stroke-width="4"/>'
        )
    if k == "parking":
        emit('<path d="M-9 17V-16H3 A10 10 0 0 1 3 4 H-9" stroke-width="6.5"/>')
    end()
    end()


def tree(x, y, r):
    disc(x + 2.5, y + 4, r + 1, "#3C4F37", 'opacity=".15"')
    disc(x, y, r, "#6A8F67", 'stroke="#5E7F57" stroke-width="1.1"')
    disc(x - r * 0.13, y - r * 0.18, r * 0.84, "#8FAE72")
    disc(x - r * 0.29, y - r * 0.37, r * 0.5, "#AAC581")
    line([(x - r * 0.37, y + r * 0.46), (x + r * 0.37, y - r * 0.39)], "#5F804D", 1.75, 'opacity=".6"')


def roof(x, y, w, h, k, gable=False):
    # The top-down, symbolic roofs represent map footprints; markers stay at the exact game coordinates.
    color = base[k]
    edge = dark[k]
    rect(x - w / 2 + 4, y - h / 2 + 6, w, h, "#455345", 3, 'opacity=".17"')
    rect(x - w / 2, y - h / 2, w, h, color, 3, f'stroke="{edge}" stroke-width="2.6"')
    a = min(h / 2, w / 2)
    b = 0 if gable else a * 0.67
    if w >= h or gable:
        poly(
            [(x - w / 2, y - h / 2), (x + w / 2, y - h / 2), (x + w / 2 - b, y), (x - w / 2 + b, y)],
            "#fff7eb",
            'opacity=".25"',
        )
        poly(
            [(x + w / 2, y + h / 2), (x - w / 2, y + h / 2), (x - w / 2 + b, y), (x + w / 2 - b, y)],
            "#6c4021",
            'opacity=".13"',
        )
        line([(x - w / 2 + b, y), (x + w / 2 - b, y)], edge, 2.2)
    else:
        poly(
            [(x - w / 2, y - h / 2), (x - w / 2, y + h / 2), (x, y + h / 2 - b), (x, y - h / 2 + b)],
            "#fff7eb",
            'opacity=".26"',
        )
        poly(
            [(x + w / 2, y + h / 2), (x + w / 2, y - h / 2), (x, y - h / 2 + b), (x, y + h / 2 - b)],
            "#6c4021",
            'opacity=".13"',
        )
        line([(x, y - h / 2 + b), (x, y + h / 2 - b)], edge, 2.2)


def actual_plot(pos, title, kind):
    x, z = pos
    side = 1 if x < town["center"][0] else -1

    # Settlement._root = ±PI/2. Project a local x,z offset to the phone chart.
    def tr(u, v):
        return xy(x - side * v, z + side * u)

    group(title)
    poly([tr(-8.35, -11.7), tr(8.35, -11.7), tr(8.35, 11.2), tr(-8.35, 11.2)], "#E1DBBB")
    line(
        [tr(-6, -11.7), tr(-8.35, -11.7), tr(-8.35, 11.2), tr(8.35, 11.2), tr(8.35, -11.7), tr(6, -11.7)],
        "#B4A075",
        3.0,
    )
    for a in [-7, 7]:
        tree(*tr(a, 9.5), 17.5)
        for b in [-8.7, -3.3]:
            X, Y = tr(a, b)
            rect(
                X - 1.7 * S,
                Y - 0.67 * S,
                3.4 * S,
                1.34 * S,
                "#8CA367",
                3,
                'stroke="#94865B" stroke-width="1.4"',
            )
            for u in [-1.04, 0, 1.04]:
                disc(X + u * S, Y, 3.4, "#687F47")
    line([tr(-3.6, -11.7), tr(-3.6, -5.36)], "#F8F2DA", 2.1 * S)
    for i in range(6):
        line([tr(-4.7, -7.5 - i * 0.68), tr(-2.5, -7.5 - i * 0.68)], "#C6B699", 1.2)
    roof(*tr(0, -0.96), 13.2 * S, 13.1 * S, kind, True)
    icon(*xy(x, z), kind, 29 if kind == "home" else 35)
    end()


def callout(k, x, y, wire=None, size=40, txt=None):
    labeltxt = txt or p[k]["name"]
    if wire:
        line(wire, bg, 7)
        line(wire, dark[k], 2.75)
        disc(*wire[-1], 5.5, dark[k], f'stroke="{bg}" stroke-width="2.2"')
    label(x, y, labeltxt, size, dark[k], halo=7.0)


def trunk():
    streets = c["CHASHMASOR_STREETS"]
    roads = {r["id"]: r for r in data["roads"]}
    valley = roads["valley"]["points"]
    assert (
        streets[0]["points"][0] == streets[1]["points"][0]
        and streets[0]["points"][-1] == streets[1]["points"][-1]
    )
    segments = [(r["points"], r["width"]) for r in streets]
    segments.extend(
        [
            (valley[-3:-1] + [streets[0]["points"][0]], roads["valley"]["width"]),
            ([streets[0]["points"][-1], valley[-1]], roads["valley"]["width"]),
            (roads["spring"]["points"][:2], roads["spring"]["width"]),
            (roads["meadow"]["points"][-2:], roads["meadow"]["width"]),
        ]
    )
    for style, extra, attr in [("#D7D2B5", 14, ""), (roadborder, 4, ""), (road, 0, "")]:
        for q, h in segments:
            world(q, style, h * S * 2 + extra, attr)
    for q, h in segments:
        world(q, "#D0BE95", 2.25, 'stroke-dasharray="12 12"')


def paths():
    walks = c["CHASHMASOR_WALKS"][:]
    hos = p["hospital"]
    walks.extend([[hos["approach_turn"], hos["entrance"], hos["doorway"]]])
    # One quoted segment of the phone walking route shares the valley carriageway.
    hub = dest["hospital"]["points"][0]
    joint = c["CHASHMASOR_STREETS"][0]["points"][0]
    link = hos["road_link"]
    assert dest["hospital"]["points"][1] == link and all(v[0] == hub[0] for v in (joint, link))
    assert link[1] < joint[1] < hub[1]
    walks.append([joint, link])
    for style, w, ext in [(bg, 18, ""), (ped, 6, 'stroke-dasharray="3.5 10.5"')]:
        for q in walks:
            world(q, style, w, ext)
    for point in p.values():
        disc(*xy(*point["entrance"]), 7.7, ped, 'stroke="#FCF9EE" stroke-width="3"')


def contour():
    # Marching squares on the two-metre Godot terrain grid. A single outside
    # row closes all lines beyond the clip, with no visible artificial edges.
    t = data["terrain"]
    a = t["samples"]
    h = len(a)
    w = len(a[0])

    def sample(i, j):
        return a[j][i] if 0 <= i < w and 0 <= j < h else -1.0

    for level in (92.35, 93.8, 95.5, 97.5, 99.5, 101.5, 103.5, 105.5, 107.5):
        level += 1.0e-7
        graph = {}
        coords = {}
        for j in range(-1, h):
            for i in range(-1, w):
                corners = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]
                values = [sample(*v) for v in corners]
                if min(values) > level or max(values) < level:
                    continue
                ends = []
                for k in range(4):
                    a0, a1 = values[k], values[(k + 1) % 4]
                    if (a0 > level) == (a1 > level):
                        continue
                    u, v = corners[k], corners[(k + 1) % 4]
                    edge = tuple(sorted((u, v)))
                    ends.append(edge)
                    if edge not in coords:
                        ratio = (level - a0) / (a1 - a0)
                        x = u[0] + (v[0] - u[0]) * ratio
                        z = u[1] + (v[1] - u[1]) * ratio
                        coords[edge] = xy(t["x0"] + x * t["step"], t["z0"] + z * t["step"])
                if len(ends) == 4 and (sum(values) > level * 4) != (values[0] > level):
                    ends = ends[1:] + ends[:1]
                for start, finish in zip(ends[::2], ends[1::2]):
                    graph.setdefault(start, []).append(finish)
                    graph.setdefault(finish, []).append(start)
        loops = []
        while graph:
            edge = next(iter(graph))
            loop = []
            while edge in graph:
                loop.append(coords[edge])
                one, two = graph.pop(edge)
                edge = one if one in graph else two
            loops.append("M" + pts(loop) + "Z")
        if loops:
            d = "".join(loops)
            emit(
                f'<path d="{d}" fill="#86A66F" fill-rule="evenodd" fill-opacity=".12" stroke="#658667" stroke-width="1.25" stroke-opacity=".46"/>'
            )


def bazaar():
    x, y = xy(*p["bazaar"]["position"])
    w, h = [S * v for v in p["bazaar"]["footprint"]]
    group("Бозорча", x, y)
    rect(-w / 2, -h / 2, w, h, "#F7E1B4", 8, 'stroke="#CC9153" stroke-width="2.4"')
    for i in (-1, 1):
        for j in (-1, 1):
            cx = i * 6 * S
            cy = j * 4 * S
            ww = 8.46 * S
            hh = 4.90 * S
            roof(cx, cy, ww, hh, "bazaar")
            for k in range(5):
                xk = cx - ww * 0.43 + k * ww * 0.192
                rect(xk, cy + hh * 0.26, ww * 0.095, hh * 0.206, "#FAD49A", 1.8)
    for sign in [-1, 1]:
        # Project the open through-aisle under the roof.
        rect(
            -2.35 * S,
            sign * 4.08 * S - 2.45 * S,
            4.7 * S,
            4.9 * S,
            "#397B78",
            4,
            'stroke="#285B59" stroke-width="2"',
        )
        for w0 in [13, 5.4]:
            line(
                [(0, sign * h / 2), (0, sign * 21.5)],
                bg if w0 == 13 else ped,
                w0,
                "" if w0 == 13 else 'stroke-dasharray="3.5 10.5"',
            )
    end()
    label(x, y + 13.5, "Бозорча", 42, dark["bazaar"], halo=7, hcol="#FFF3DA")


def civic():
    for k in ["hospital", "shop", "pharmacy", "school", "public_reception"]:
        f = p[k]
        x, y = xy(*f["position"])
        w, h = dest[k]["footprint"]
        group(f["name"])
        roof(x, y, w * S, h * S, k)
        icon(x, y, k, 36 if k in ("hospital", "school") else 32)
        end()
    bazaar()


def scale():
    x, y = 84, 1498
    u = S * 10
    rect(x - 22, y - 60, 2 * u + 79, 96, bg, 10, 'opacity=".88"')
    for i in range(2):
        rect(x + i * u, y, u, 12, ink if i == 0 else bg, 0, f'stroke="{ink}" stroke-width="2.5"')
        label(x + i * u, y - 12, str(i * 10), 28, ink)
    label(x + 2 * u + 5, y - 12, "20 м", 28, ink)


def banner():
    label(58, 101, "Чашмасор", 90, ink, anchor="left")
    label(65, 154, "Нақшаи маркази шаҳрак", 38, ink, anchor="left")
    # A short textile border, outside the measured map.
    label(1200, 95, "OROM", 42, ink, anchor="right")
    for i in range(7):
        x = 1007 + i * 29.25
        y = 133
        col = ["#136C64", "#AA472A", "#C3893B", "#2F5969"][i % 4]
        poly([(x - 13, y), (x, y - 13), (x + 13, y), (x, y + 13)], col)
        poly([(x - 5, y), (x, y - 5), (x + 5, y), (x, y + 5)], bg)


def legend():
    y = 1630
    line([(67, y), (148, y)], roadborder, 26)
    line([(67, y), (148, y)], road, 21)
    line([(67, y), (148, y)], "#C6AF84", 2, 'stroke-dasharray="8 8"')
    label(181, y + 12, "Роҳи мошин", 34, ink, anchor="left")
    line([(459, y), (541, y)], ped, 7, 'stroke-dasharray="4 10.5"')
    label(568, y + 12, "Роҳи пиёда", 34, ink, anchor="left")
    icon(872, y, "home", 28)
    label(921, y + 12, "Хонаҳои сокинон", 32, ink, anchor="left")


def extras_before():
    # Canopies are symbolic; the centres and scale factors use the placed grove.
    grove = json.loads((root / "trees.json").read_text())
    group("Дарахтони шаҳрак", attrs='opacity=".87"')
    for x, z, factor in grove:
        u, v = xy(x, z)
        radius = factor * 13.1
        # Conventional map generalization: suppress a decorative canopy where it
        # would collide with a place name. Never shift it to another location.
        if any(
            a - radius - 5 < u < b + radius + 5 and t - radius - 5 < v < d + radius + 5
            for _, a, t, b, d in reserved
        ):
            continue
        tree(u, v, radius)
    end()
    xp, yp = xy(*c["CHASHMASOR_PARKING"])
    group("Таваққуфгоҳ", xp, yp)
    rect(-6.15 * S, -3.55 * S, 12.3 * S, 6.95 * S, "#BFC5B6", 4, 'stroke="#7F9283" stroke-width="2"')
    for i in [-2, -1, 0, 1, 2]:
        line([(i * 3 * S, -2.67 * S), (i * 3 * S, 2.93 * S)], bg, 3)
    end()


def extras_after():
    xp, yp = xy(*c["CHASHMASOR_PARKING"])
    icon(xp, yp, "parking", 28)
    xb, yb = xy(*c["CHASHMASOR_SHELTER"])
    rect(xb - 13, yb - 27, 26, 54, "#8FA09C", 2, 'stroke="#4E635D" stroke-width="1.6"')
    icon(xb, yb, "bus", 25)
    xg, yg = xy(*c["CHASHMASOR_GARDEN"])
    group("Айвони боғ", xg, yg)
    rect(-29, -25, 58, 50, "#A97851", 3, 'stroke="#835638" stroke-width="2"')
    for i in range(-3, 4):
        line([(-30, i * 7.1), (30, i * 7.1)], "#ECD3A8", 4)
    end()
    xf, yf = xy(*c["CHASHMASOR_FOUNTAIN"])
    group("Фаввора", xf, yf)
    for r, col in [(25, "#879B89"), (22, "#ECE4C9"), (19, "#43878E"), (18, "#7CBBBB")]:
        poly(
            [
                (math.cos((i + 0.5) * math.pi / 4) * r, math.sin((i + 0.5) * math.pi / 4) * r)
                for i in range(8)
            ],
            col,
        )
    for i in range(6):
        a = math.pi * i / 3.0
        line([(math.cos(a) * 4, math.sin(a) * 4), (math.cos(a) * 12, math.sin(a) * 12)], bg, 2.1)
    disc(0, 0, 5, bg)
    end()
    callout(
        "parking",
        xp + 105,
        yp - 164,
        [(xp + 106, yp - 145), (xp + 106, yp - 93), (xp + 42, yp - 38)],
        34,
        "Таваққуфгоҳ",
    )
    callout("bus", xb + 173, yb + 12, [(xb + 90, yb), (xb + 32, yb)], 34, "Истгоҳ")
    callout("garden", xg - 241, yg + 12, [(xg - 163, yg), (xg - 35, yg)], 34, "Айвон")


def draw_labels():
    # Small adjustments to a site move both its label and pointer. Large
    # changes can require manual displacement; the overlap check must still pass.
    specifications = [
        ("hospital", -154, -170, [(-148, -151), (-148, -92), (-94, -38)], 39),
        ("pharmacy", -49, -170, [(-47, -150), (-47, -77), (-25, -35)], 39),
        ("shop", -16, -170, [(-22, -150), (-22, -92), (-22, -34)], 39),
        ("school", -25, -110, [(-25, -92), (-13, -74)], 42),
        ("public_reception", 15, -105, [(15, -87), (9, -51)], 40),
    ]
    for k, dx, dy, wire, size in specifications:
        x, y = xy(*p[k]["position"])
        callout(k, x + dx, y + dy, [(x + u, y + v) for u, v in wire], size)
    x, y = xy(*town["community"])
    label(x + 20, y + 194, "Устохона ва", 35, dark["service"], halo=6)
    label(x + 20, y + 234, "чойхона", 35, dark["service"], halo=6)


def create():
    # Compute label exclusion rectangles before the lower map layers are drawn.
    global reserved
    extras_after()
    draw_labels()
    reserved = labels.copy()
    out.clear()
    labels.clear()
    emit(
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}" stroke-linecap="round" stroke-linejoin="round" role="img">'
    )
    emit("<title>OROM · Чашмасор · Нақшаи маркази шаҳрак</title>")
    emit("<desc>Нақша аз рӯи мавқеи биноҳо ва роҳҳои харитаи дохили бозӣ тартиб дода шудааст.</desc>")
    emit(
        '<defs><clipPath id="townframe"><rect x="30" y="183" width="1200" height="1376" rx="20"/></clipPath></defs>'
    )
    rect(0, 0, W, H, bg)
    banner()
    emit('<g clip-path="url(#townframe)">')
    rect(*fr, land)
    contour()
    for x in range(230, 340, 10):
        for z in range(1470, 1590, 10):
            u, v = xy(x, z)
            line([(u - 4, v), (u + 4, v)], "#A8AC8B", 1.3, 'opacity=".61"')
            line([(u, v - 4), (u, v + 4)], "#A8AC8B", 1.3, 'opacity=".61"')
    extras_before()
    trunk()
    paths()
    for h in town["homes"]:
        actual_plot(h["center"], h["name"], "home")
    actual_plot(town["community"], town["service_name"], "service")
    civic()
    extras_after()
    draw_labels()
    scale()
    end()
    rect(*fr, "none", 20, 'stroke="#D0D1BB" stroke-width="2"')
    legend()
    emit("</svg>")
    target = root / "plan.svg"
    target.write_bytes(("\n".join(out) + "\n").encode("utf8"))
    ElementTree.parse(target)
    for i, (t, x1, y1, x2, y2) in enumerate(labels):
        assert x1 > 0 and y1 > 0 and x2 < W and y2 < H, (t, x1, y1, x2, y2)
        for s, a, b, u, v in labels[:i]:
            assert max(x1, a) >= min(x2, u) or max(y1, b) >= min(y2, v), (t, s)
    print(
        len(labels),
        "labels, no overlaps;",
        len(data["places"]),
        "native place records;",
        len(c["CHASHMASOR_WALKS"]),
        "native paths",
    )
    (root / "checks.json").write_text(
        json.dumps(
            dict(
                sha256=hashlib.sha256(target.read_bytes()).hexdigest(),
                scale=S,
                projection="x right, z down, matches phone map",
                labels=labels,
                markers=[
                    (place["name"], place["position"], xy(*place["position"])) for place in data["places"]
                ],
                observed_phone_links=dest,
                extras={
                    k: v
                    for k, v in c.items()
                    if k
                    in (
                        "CHASHMASOR_GARDEN",
                        "CHASHMASOR_FOUNTAIN",
                        "CHASHMASOR_PARKING",
                        "CHASHMASOR_SHELTER",
                    )
                },
                survey=source["results"],
            ),
            ensure_ascii=False,
            indent=2,
        ),
        encoding="utf8",
    )


if __name__ == "__main__":
    create()
