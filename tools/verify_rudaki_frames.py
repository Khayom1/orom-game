"""Strict offline rudaki camera evidence check; no Unity/Unreal or Android claims."""
import argparse,hashlib,json
from pathlib import Path
import struct
P=argparse.ArgumentParser(description=__doc__)
P.add_argument("manifest",type=Path)
A=P.parse_args()
m=json.loads(A.manifest.read_text())
assert m["road_source"]=="https://www.openstreetmap.org/way/398042157"
assert abs(m["segment_m"]-111.)<1e-8 and m["daylight_local"].endswith("T14:00:00+05:00")
assert m["renderer"].startswith("Blender ") and "Cycles CPU" in m["renderer"]
def sha(p):return hashlib.sha256(Path(p).read_bytes()).hexdigest()
assert m["source_sha256"]==sha(m["source_blend"])
views={view["name"]:view for view in m["views"]}
assert set(views)=={"street","driver"},tuple(views)
for name,rec in views.items():
    out=A.manifest.parent/Path(rec["output"]).name
    data=out.read_bytes()
    assert len(data)>32768 and data[:8]==b"\x89PNG\r\n\x1a\n"
    assert data[12:16]==b"IHDR"
    dims=struct.unpack("!II",data[16:24])
    assert dims==tuple(m["frame_px"]), dims
    assert sha(out)==rec["sha256"]
    assert rec["target_surface"]["object"].startswith("Roads_")
    assert rec["target_surface"]["surface_material"].startswith("Asphalt")
    assert abs(rec["above_surface_m"]-({"street":1.65,"driver":1.16}[name]))<1e-7
assert views["street"]["camera_surface"]["object"].startswith("Curbs_")
assert views["driver"]["camera_surface"]["object"].startswith("Roads_")
print(f"PASS | {len(views)} independently verifiable {m['frame_px'][0]}×{m['frame_px'][1]} Blender frames")
if m["optional_authored_overlay"]:
    print("overlay source SHA256:",sha(m["optional_authored_overlay"]))
