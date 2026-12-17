"""Lossless externalization of identical GLB image buffers, with valid glTF 2 views.
Retains the original author GLBs outside the exported project.
"""
import hashlib
import json
import struct
import sys
from pathlib import Path

source, output = (Path(x) for x in sys.argv[1:])
output.mkdir(parents=True, exist_ok=True)
for path in sorted(source.glob("*.glb")):
    data = path.read_bytes()
    n, = struct.unpack_from("<I", data, 12)
    gltf = json.loads(data[20:20+n])
    original_geometry = memoryview(data)[28+n:]
    images = gltf.get("images", [])
    image_views = {}
    for image in images:
        i = image.pop("bufferView")
        view = gltf["bufferViews"][i]
        start = view.get("byteOffset", 0)
        raw = original_geometry[start:start+view["byteLength"]]
        suffix = {"image/jpeg":".jpg", "image/png":".png"}[image.pop("mimeType")]
        name = "texture-"+hashlib.sha256(raw).hexdigest()[:20]+suffix
        (output/name).write_bytes(raw)
        image_views[i] = name
        image["uri"] = name
    packed = bytearray()
    new_views, remap = [], {}
    for i, view in enumerate(gltf["bufferViews"]):
        if i in image_views:
            continue
        start = view.get("byteOffset", 0)
        raw = original_geometry[start:start+view["byteLength"]]
        packed.extend(b"\0"*((-len(packed))%4))
        remap[i] = len(new_views)
        new_views.append({**view,"byteOffset":len(packed)})
        packed.extend(raw)
    for accessor in gltf["accessors"]:
        accessor["bufferView"] = remap[accessor["bufferView"]]
        assert "sparse" not in accessor
    stem = path.stem + ".bin"
    gltf["buffers"] = [{"uri":stem, "byteLength":len(packed)}]
    gltf["bufferViews"] = new_views
    (output/stem).write_bytes(packed)
    (output/(path.stem+".gltf")).write_text(json.dumps(gltf,separators=(",",":")))
