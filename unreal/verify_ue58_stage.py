"""Check the complete Unreal 5.8 input stage before launching the editor."""
from pathlib import Path
import argparse
import hashlib
import json
import struct

BMW_ID = "8f74fb3420e24213aaeea33dc99450a3"

def load(p):
    return json.loads(p.read_text(encoding="utf-8"))

def verify_glb(path, sha):
    data = path.read_bytes()
    if len(data) < 20 or hashlib.sha256(data).hexdigest() != sha:
        raise ValueError(f"Missing data or digest mismatch: {path.name}")
    magic, version, length, size, kind = struct.unpack_from("<5I", data)
    if (magic, version, length, kind) != (0x46546C67, 2, len(data), 0x4E4F534A) or not 0 < size <= len(data)-20:
        raise ValueError(f"Invalid GLB header: {path.name}")
    doc = json.loads(data[20:20+size])
    if len(doc.get("meshes", [])) != 1 or doc.get("animations") or doc.get("cameras"):
        raise ValueError(f"Expected one static mesh: {path.name}")
    if any(row.get("uri") for group in ("images","buffers") for row in doc.get(group, [])):
        raise ValueError(f"External references in {path.name}")
    return doc

def verify(stage):
    interchange = stage / "interchange"
    rows = load(interchange / "conversion.json")
    panj = load(stage / "panj_civic_art.json")
    load(stage / "panj_approach.json")["market"]
    expected = {"bazaar_near.glb","bazaar_far.glb","road_approach.glb"} | {row["file"] for row in panj}
    names = {row["file"] for row in rows}
    if not expected <= names:
        raise ValueError(f"Missing Panj files in manifest: {sorted(expected-names)}")
    for row in rows:
        name = row["file"]
        if Path(name).name != name or not name.endswith(".glb"):
            raise ValueError("Unexpected Panj path")
        verify_glb(interchange / name, row["sha256"])
    yz = stage / "yozgand"
    yz_manifest = load(yz / "yozgand_static.json")
    for row in yz_manifest["rows"]:
        name = row["file"]
        if Path(name).name != name or not name.endswith(".glb"):
            raise ValueError("Unexpected Yozgand path")
        verify_glb(yz / name, row["sha256"])
    bmw = load(interchange / "orr_bmw_m5_cs.json")
    if bmw["model_id"] != BMW_ID or not bmw["license"].startswith("CC"):
        raise ValueError("Wrong BMW source or missing attribution")
    mesh = verify_glb(interchange / "orr_bmw_m5_cs.glb", bmw["sha256"])
    triangles = sum(mesh["accessors"][p["indices"]]["count"]//3 for p in mesh["meshes"][0]["primitives"])
    if triangles != bmw["triangles"] or abs(bmw["blender_metres"][1]-5.001)>0.01:
        raise ValueError("BMW details do not match its provenance record")
    return len(rows), len(yz_manifest["rows"]), triangles

if __name__ == "__main__":
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument("stage", type=Path)
    args=cli.parse_args()
    panj,yz,bmw=verify(args.stage)
    print(f"OROM stage verified: {panj} Panj inputs, {yz} Yozgand inputs, one BMW ({bmw:,} triangles).")
