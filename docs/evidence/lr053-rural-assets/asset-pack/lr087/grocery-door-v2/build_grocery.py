#!/usr/bin/env python3
"""Original OROM grocery correction against immutable ../shops at 284c82d.

Use Python 3.10+ with the standard library. Never modifies stock assets.
"""
import argparse
import hashlib
import importlib.util
import json
from pathlib import Path
import struct

HERE = Path(__file__).resolve().parent
SOURCE = HERE.parent / "shops"
PIN = "284c82db8791059681ddfcd6a5e246d19b034108"
HASHES = {
    "build_shops.py": "f623bc7ad735c88e2be219d64b8340503fe0feb26b9ff85fd73c50c8ac926171",
    "grocery-near.glb": "1ef0b88ce92c247b70ed2a593b87d7d281d88a08f77aff634dec8df33b7fee00",
    "grocery-far.glb": "bbdf2b6ae9b114035e1489a4088b70ae6f5fdefe95a4a1c270507d47dc107e0a",
    "grocery-door-leaf.glb": "a8dc32fe2798d66bff3bf6645f651a983f814449717d824fe15638f4b4c2b93c",
    "shop-proxies.json": "bf318705fa02954a41a8f4381d6fa2128e1cc75f29b28518e30f8e3ebf1e3899",
}
NEAR = "grocery-near-v2.glb"
FAR = "grocery-far-v2.glb"
LEAF = "grocery-door-leaf-v2.glb"
CONTRACT = "grocery-proxies-v2.json"
BOX_NAMES = ("panel", "lightwood", "glass", "lower-inset", "outer-pull", "inner-pull")


def require(ok, message):
    if not ok:
        raise ValueError(message)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def pinned_inputs():
    data = {path: (SOURCE / path).read_bytes() for path in HASHES}
    for path, sha in HASHES.items():
        require(digest(data[path]) == sha, "Wrong input: " + path)
    return data


def load_authoring(source_code):
    # Compile the exact bytes we hashed, not a second read or a cached pyc.
    spec = importlib.util.spec_from_file_location("pinned_284c82d_shops", SOURCE / "build_shops.py")
    module = importlib.util.module_from_spec(spec)
    exec(compile(source_code, str(SOURCE / "build_shops.py"), "exec"), module.__dict__)
    return module


def read_glb(blob):
    require(struct.unpack_from("<4sII", blob) == (b"glTF", 2, len(blob)), "GLB header")
    size, kind = struct.unpack_from("<I4s", blob, 12)
    require(kind == b"JSON" and size % 4 == 0, "JSON chunk")
    doc = json.loads(blob[20:20+size])
    length, kind = struct.unpack_from("<I4s", blob, 20+size)
    require(kind == b"BIN\0" and length % 4 == 0 and 28+size+length == len(blob), "BIN chunk")
    return doc, bytearray(blob[28+size:])


def leaf_boxes(blob):
    doc, binary = read_glb(blob)
    count = doc["accessors"][3]["count"]
    require(count == 6*36, "Expected 72 leaf triangles")
    indices = struct.unpack_from(f"<{count}H", binary, doc["bufferViews"][1]["byteOffset"])
    result = []
    for i, name in enumerate(BOX_NAMES):
        points = [struct.unpack_from("<3f", binary, j*28) for j in indices[i*36:(i+1)*36]]
        result.append({"name": name, "min_m": [round(min(v), 6) for v in zip(*points)],
                       "max_m": [round(max(v), 6) for v in zip(*points)]})
    return result


def corrected_leaf(module):
    axes = []
    m = module.Model()
    for body in module.door("grocery").faces:
        vertices, color, _, _ = body
        relocated = []
        for x, y, z in vertices:
            # Move only the raised hinge-side decorative starts. All hinges
            # rotate about x=z=0; axis moves +15 mm in the shell contract.
            if x in (0.087, 0.102):
                x += 0.078
            relocated.append((x, y, max(z, -0.045) - 0.015))
        axes.append(relocated)
        m.face(relocated, color)
    require(len(axes) == 36, "Expected six independent leaf boxes")
    return m


def diagram(stock, corrected, stock_leaf, new_leaf):
    """Generate a same-scale plan view for review. No external fonts/assets."""
    from math import cos, radians, sin
    parts = [
        '<svg xmlns="http://www.w3.org/2000/svg" width="960" height="490" viewBox="0 0 960 490" role="img">',
        '<title>OROM grocery entrance: pinned stock compared with corrected door</title>',
        '<rect width="960" height="490" fill="#212b27"/>',
        '<g font-family="sans-serif" fill="#f1eadb">',
        '<text x="28" y="43" font-size="25" font-weight="bold">OROM · ХӮРОКВОРӢ · entrance geometry</text>',
        '<text x="28" y="69" font-size="14" fill="#bfcabd">Same-scale source plan · authoring units in metres · +Z frontage up</text>',
    ]
    for i, (record, raw, title, result, accent) in enumerate((
        (stock, stock_leaf, "Pinned stock · 1.08 m", "−3 mm jamb overlap · +9 mm open path", "#ed9b85"),
        (corrected, new_leaf, "Corrected · 1.20 m", "+12 mm jamb · +69 mm open path", "#83d5a4"),
    )):
        left = 28 + 458*i
        center = left + 223
        origin = 313
        scale = 178
        x0, _, z0 = record["door"]["opening_center_m"]
        hx, _, hz = record["door"]["hinge_when_closed_m"]
        opening = record["door"]["clear_w_h_m"][0]
        door_left, door_right = x0-opening*0.5, x0+opening*0.5
        boxes = leaf_boxes(raw)

        def px(x): return center + (x-x0)*scale
        def py(z): return origin - (z-z0)*scale

        def rect(xl, xr, zl, zr, color, opacity=1.0):
            parts.append(f'<rect x="{px(xl):.3f}" y="{py(zr):.3f}" width="{(xr-xl)*scale:.3f}" '
                         f'height="{(zr-zl)*scale:.3f}" fill="{color}" opacity="{opacity}"/>')

        parts.extend((
            f'<rect x="{left}" y="94" width="446" height="358" rx="10" fill="#2d3b34"/>',
            f'<text x="{left+16}" y="124" font-size="19" font-weight="bold">{title}</text>',
        ))
        rect(x0-.45, x0+.45, z0-.35, z0+1.0, "#90af99", .36)
        rect(x0-1.05, door_left, z0-.18, z0, "#a69c82")
        rect(door_right, x0+1.05, z0-.18, z0, "#a69c82")
        rect(door_left-.07, door_left, z0-.025, z0+.051, "#6b7768")
        rect(door_right, door_right+.07, z0-.025, z0+.051, "#6b7768")
        for angle, opacity in ((0, .28), (88, .32), (90, .92)):
            c, s = cos(radians(angle)), sin(radians(angle))
            for b in boxes:
                al, _, bl = b["min_m"]; ar, _, br = b["max_m"]
                pts = [(al,bl),(ar,bl),(ar,br),(al,br)]
                xy = " ".join(f"{px(hx+x*c-z*s):.3f},{py(hz+x*s+z*c):.3f}" for x,z in pts)
                parts.append(f'<polygon points="{xy}" fill="{accent}" fill-opacity="{opacity}"/>')
        parts.extend((
            f'<circle cx="{px(hx):.3f}" cy="{py(hz):.3f}" r="4" fill="{accent}"/>',
            f'<text x="{center}" y="398" text-anchor="middle" font-size="13">0.90 m centered route strip</text>',
            f'<text x="{center}" y="426" text-anchor="middle" font-size="15" fill="{accent}">{result}</text>',
        ))
    parts.append('<text x="28" y="476" font-size="13" fill="#bfcabd">Muted panels: 0° and 88° · solid leaf: 90° · no native collision/placement claim</text>')
    return ("\n".join(parts + ["</g></svg>", ""])).encode()


def build():
    inputs = pinned_inputs()
    module = load_authoring(inputs["build_shops.py"])
    variant = "grocery"
    shop = module.SHOPS[variant]
    require(shop["door_w"] == 1.08 and shop["door_x"] == -1.45, "Stock opening drift")
    for name, model in (("grocery-near.glb", module.make(variant, True)),
                        ("grocery-far.glb", module.make(variant, False)),
                        ("grocery-door-leaf.glb", module.door(variant))):
        require(module.glb(model, name)[0] == inputs[name], "Stock byte replay failed: " + name)

    # Enlarge only the centered doorway, by 60 mm on each side. Original
    # shop and general variant remain in the inherited sibling directory.
    shop["door_w"] = 1.20
    near = module.make(variant, True)
    far = module.make(variant, False)
    blob, leaf_stat = module.glb(corrected_leaf(module), LEAF)
    near_blob, near_stat = module.glb(near, NEAR)
    far_blob, far_stat = module.glb(far, FAR)
    record = module.footprint(variant, near)
    door = record["door"]
    door["hinge_when_closed_m"] = [-2.029, 0.120, 2.220]
    door["pairing"] = "grocery-door-v2 only; shell, leaf and pivot are not mix-and-match"
    door["yaw_range_degrees_y"] = [-90.0, 0.0]
    door["route_witness_degrees_y"] = [-90.0, -88.0]
    door["native_gate"] = ("No overshoot. Do not enable the passage until fully open and "
                           "unobstructed in the native controller.")
    door["leaf"] = dict(leaf_stat, file=LEAF, local_boxes_m=leaf_boxes(blob))
    record["shells"] = {"near": dict(near_stat, file=NEAR), "far": dict(far_stat, file=FAR)}
    record["stock_inputs"] = {"commit": PIN, "relative_dir": "../shops", "sha256": HASHES}
    contract = json.dumps(record, ensure_ascii=False, sort_keys=True, indent=2).encode() + b"\n"
    chart = diagram(json.loads(inputs["shop-proxies.json"])["grocery"], record,
                    inputs["grocery-door-leaf.glb"], blob)
    return {NEAR: near_blob, FAR: far_blob, LEAF: blob, CONTRACT: contract, "grocery-swing.svg": chart}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output-dir", type=Path, required=True)
    output = parser.parse_args().output_dir.resolve()
    require(not output.is_relative_to(SOURCE.resolve()), "Preserve original inputs")
    outputs = build()
    output.mkdir(parents=True, exist_ok=True)
    require(all(not (output/name).exists() and not (output/name).is_symlink() for name in outputs),
            "Use a fresh replay directory; never overwrite an existing asset")
    for filename, payload in outputs.items():
        with (output/filename).open("xb") as stream:
            stream.write(payload)
        print(digest(payload), filename)
