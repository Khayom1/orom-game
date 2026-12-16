#!/usr/bin/env python3
"""Rebuild the general-shop door against immutable ../shops at 284c82d.
Python 3.10+ stdlib. Never writes to the input package.
"""
import argparse
import hashlib
import json
from pathlib import Path
import struct

HERE = Path(__file__).resolve().parent
SOURCE = HERE.parent / "shops"
PIN = "284c82db8791059681ddfcd6a5e246d19b034108"
HASHES = {
    "general-near.glb": "b8c57f23f96b9e3b43fb632637524003dca6c695b3bd781567e685c66cad28a3",
    "general-far.glb": "b74b11cd1e4abfe847dbb5b095bfccc801d9131c923f4da9bf2a1eae4e58f960",
    "general-door-leaf.glb": "34a42d9e1acc55fed51a39e6614435ea9ecdf863d036a782c7089cdadf3a672e",
    "shop-proxies.json": "bf318705fa02954a41a8f4381d6fa2128e1cc75f29b28518e30f8e3ebf1e3899",
}
LEAF = "general-door-leaf-v2.glb"
CONTRACT = "general-proxies-v2.json"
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


def read_glb(blob):
    require(struct.unpack_from("<4sII", blob) == (b"glTF", 2, len(blob)), "GLB header")
    size, kind = struct.unpack_from("<I4s", blob, 12)
    require(kind == b"JSON" and size % 4 == 0, "JSON chunk")
    doc = json.loads(blob[20:20+size])
    length, kind = struct.unpack_from("<I4s", blob, 20+size)
    require(kind == b"BIN\0" and length % 4 == 0 and 28+size+length == len(blob), "BIN chunk")
    return doc, bytearray(blob[28+size:])


def encode_glb(doc, binary):
    header = json.dumps(doc, sort_keys=True, separators=(",", ":")).encode()
    header += b" " * (-len(header) % 4)
    return (struct.pack("<4sII", b"glTF", 2, 28+len(header)+len(binary))
            + struct.pack("<I4s", len(header), b"JSON") + header
            + struct.pack("<I4s", len(binary), b"BIN\0") + binary)


def rebase_leaf(original):
    # Hinge axis moves 15 mm toward +Z. Keep the closed panel fixed by
    # translating all local Z coordinates back. Recess the inner pull by
    # the same 15 mm, so the outer open extent on the route side is unchanged.
    doc, data = read_glb(original)
    positions = doc["accessors"][0]
    require(positions["count"] == 144 and doc["bufferViews"][0]["byteStride"] == 28,
            "Unexpected source layout")
    for index in range(positions["count"]):
        # Pull the three raised decoration starts away from the hinge.
        # The projecting architrave is deeper than the structural jamb:
        # rebasing the main panel alone still grazes this trim near 90°.
        x = round(struct.unpack_from("<f", data, 28 * index)[0], 6)
        if x in (0.087, 0.102):
            struct.pack_into("<f", data, 28 * index, x + 0.078)
        offset = 28 * index + 8
        z = round(struct.unpack_from("<f", data, offset)[0], 6)
        shifted = max(z, -0.045) - 0.015
        struct.pack_into("<f", data, offset, shifted)
    positions["max"][2] = 0.045
    doc["nodes"][0]["name"] = doc["meshes"][0]["name"] = LEAF
    return encode_glb(doc, data)


def leaf_boxes(blob):
    # The pinned asset has six independent cuboids, each 12 triangles.
    doc, binary = read_glb(blob)
    count = doc["accessors"][3]["count"]
    require(count == 6 * 36, "Expected 72 leaf triangles")
    indices = struct.unpack_from(f"<{count}H", binary, doc["bufferViews"][1]["byteOffset"])
    result = []
    for i, name in enumerate(BOX_NAMES):
        points = [struct.unpack_from("<3f", binary, j*28) for j in indices[i*36:(i+1)*36]]
        low = [round(min(vals), 6) for vals in zip(*points)]
        high = [round(max(vals), 6) for vals in zip(*points)]
        result.append({"name": name, "min_m": low, "max_m": high})
    return result


def build():
    inputs = pinned_inputs()
    blob = rebase_leaf(inputs["general-door-leaf.glb"])
    general = json.loads(inputs["shop-proxies.json"])["general"]
    door = general["door"]
    door["hinge_when_closed_m"] = [1.131, 0.12, 2.720]
    door["pairing"] = "general-hinge-v2 only; do not interchange leaf or pivot with stock"
    door["leaf"] = {"file": LEAF, "sha256": digest(blob), "bytes": len(blob),
                    "triangles": 72, "draw_primitives": 1,
                    "local_boxes_m": leaf_boxes(blob)}
    door["yaw_range_degrees_y"] = [-90.0, 0.0]
    door["route_witness_degrees_y"] = [-90.0, -89.0]
    door["native_gate"] = ("No overshoot. Check obstruction throughout the swing. "
                           "Keep passage closed until native clearance is established.")
    general["stock_inputs"] = {"commit": PIN, "relative_dir": "../shops", "sha256": HASHES}
    contract = json.dumps(general, ensure_ascii=False, sort_keys=True, indent=2).encode() + b"\n"
    return {LEAF: blob, CONTRACT: contract}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output-dir", type=Path, required=True)
    output = parser.parse_args().output_dir.resolve()
    require(not output.is_relative_to(SOURCE.resolve()), "Preserve original inputs")
    outputs = build()
    output.mkdir(parents=True, exist_ok=True)
    for filename, payload in outputs.items():
        target = output / filename
        require(not target.is_symlink(), "Refuse output symlink")
        with target.open("xb") as stream:
            stream.write(payload)
        print(digest(payload), filename)
