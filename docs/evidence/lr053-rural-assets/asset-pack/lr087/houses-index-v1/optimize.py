#!/usr/bin/env python3
"""Reversible exact indexing for pinned LR-087 compound pairs. Standard library."""
import argparse
from copy import deepcopy
from hashlib import sha1, sha256
import json
from pathlib import Path
import struct

HERE = Path(__file__).resolve().parent
PARENT = "ec2a1e2b011cda50d00bdc0f45e03d72f521f2c3"
PINS = {
    "du_hujra_far.glb": "11f10f13c1b4e7f0ebc565649028d88a4449da5b",
    "du_hujra_near.glb": "0c7d6dd6c234ac338c277105bbeef8b9d7abb427",
    "gil_i_safed_far.glb": "bf4b94e014b92532fd4d0860ab26dcfdac174c10",
    "gil_i_safed_near.glb": "e01acff3c649d5056be8ca9a5caee9872808ce66",
    "havlii_bogh_far.glb": "1911aefd03c63898c87b9496a869ccd6d2d2d104",
    "havlii_bogh_near.glb": "b4fc1b9f0b8c3985d86bbea2763f3b3ad667b17a",
    "inventory.json": "391b064ad1aa302c01ba456d859207f4ddb447c4",
    "LICENSE.txt": "73e8215ec5a01e299daf676520b9acb812bf1798",
}
KEYS = ("POSITION", "NORMAL", "COLOR_0")
BYTES = (12, 12, 4)
ASSETS = tuple(k for k in PINS if k.endswith(".glb"))


def need(cond, reason):
    if not cond:
        raise ValueError(reason)


def git(data):
    return sha1(f"blob {len(data)}\0".encode() + data).hexdigest()


def digest(data):
    return sha256(data).hexdigest()


def document(value):
    return (json.dumps(value, sort_keys=True, ensure_ascii=False, indent=2)+"\n").encode()


def load_sources(root):
    files = {}
    for name, oid in PINS.items():
        file = root / name
        need(not file.is_symlink(), "no input symlinks")
        data = file.read_bytes()
        need(git(data) == oid, f"input pin mismatch: {name}")
        files[name] = data
    return files


def unpack(raw):
    need(struct.unpack_from("<4sII", raw) == (b"glTF", 2, len(raw)), "header")
    js, kind = struct.unpack_from("<I4s", raw, 12)
    need(js % 4 == 0 and kind == b"JSON", "JSON")
    doc = json.loads(raw[20:20+js])
    size, kind = struct.unpack_from("<I4s", raw, 20+js)
    need(kind == b"BIN\0" and size % 4 == 0 and 28 + js + size == len(raw), "BIN")
    need(doc["buffers"] == [{"byteLength":size}], "buffer layout")
    return doc, raw[28+js:]


def pack(doc, binary):
    doc["buffers"] = [{"byteLength": len(binary)}]
    head = json.dumps(doc, separators=(",", ":"), ensure_ascii=False).encode()
    head += b" " * (-len(head) % 4)
    return (struct.pack("<4sIII4s", b"glTF", 2, 28+len(head)+len(binary), len(head), b"JSON")
            + head + struct.pack("<I4s", len(binary), b"BIN\0") + binary)


def rows(doc, data, index, width):
    a = doc["accessors"][index]
    view = doc["bufferViews"][a["bufferView"]]
    start, length = view["byteOffset"], view["byteLength"]
    need(view["buffer"] == 0 and start % 4 == 0 and length == width*a["count"]
         and start + length <= len(data) and not a.get("byteOffset", 0)
         and "byteStride" not in view, "accessor layout")
    return [data[i:i+width] for i in range(start, start+length, width)]


def index_glb(raw):
    old, buf = unpack(raw)
    doc = deepcopy(old)
    binary = bytearray()
    doc["accessors"], doc["bufferViews"] = [], []

    def add(payload, count, accessor, target):
        key = len(doc["accessors"])
        doc["bufferViews"].append({"buffer": 0, "byteOffset": len(binary),
                                   "byteLength": len(payload), "target": target})
        doc["accessors"].append({**accessor, "bufferView": key, "count": count})
        binary.extend(payload)
        binary.extend(bytes(-len(binary) % 4))
        return key

    for m in doc["meshes"]:
        need(len(m["primitives"]) == 1, "source primitives changed")
        p = m["primitives"][0]
        need(set(p) == {"attributes", "material"} and set(p["attributes"]) == set(KEYS),
             "requires non-indexed LR-087 layout")
        aa = [p["attributes"][k] for k in KEYS]
        streams = [rows(old, buf, a, width) for a, width in zip(aa, BYTES)]
        need(len(set(map(len, streams))) == 1, "stream length mismatch")
        # Byte keys include split normals, hard tints and signed zeros. Reset at
        # each primitive boundary; do not share vertices with a gate or leaf.
        lut, records, indices = {}, [], []
        for row in zip(*streams):
            if row not in lut:
                lut[row] = len(records)
                records.append(row)
            indices.append(lut[row])
        need(len(records) < 65535 and len(indices) % 3 == 0, "uint16 range")
        for i, attr in enumerate(KEYS):
            a = deepcopy(old["accessors"][aa[i]])
            if attr == "POSITION":
                xyz = list(zip(*(struct.unpack("<3f", rec[i]) for rec in records)))
                a.update(min=[min(x) for x in xyz], max=[max(x) for x in xyz])
            p["attributes"][attr] = add(b"".join(rec[i] for rec in records),
                                         len(records), a, 34962)
        p["indices"] = add(struct.pack(f"<{len(indices)}H", *indices), len(indices),
                           {"type": "SCALAR", "componentType": 5123}, 34963)
    return pack(doc, binary)


def output_name(name):
    return name[:-4] + "_indexed.glb"


def products(src):
    return {output_name(name): index_glb(src[name]) for name in ASSETS}


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--source", type=Path, default=HERE.parent/"houses")
    cli.add_argument("--output", type=Path, required=True)
    opts = cli.parse_args()
    root, destination = opts.source.resolve(), opts.output.resolve()
    need(not destination.is_relative_to(root), "preserve sources")
    built = products(load_sources(root))
    destination.mkdir(exist_ok=False, parents=True)
    for name, data in built.items():
        with (destination/name).open("xb") as fh:
            fh.write(data)
        print(digest(data), name)


if __name__ == "__main__":
    main()
