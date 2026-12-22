"""Guard the original shop shell's render-only, 6 mm path separation."""
from collections import Counter
from hashlib import sha256
from pathlib import Path
import json
import struct

asset = Path(__file__).resolve().parents[2] / "assets/panj_yozgand/shop/shell.glb"
glb = bytearray(asset.read_bytes())
json_len = struct.unpack_from("<I", glb, 12)[0]
g = json.loads(glb[20:20 + json_len])
primitive = g["meshes"][0]["primitives"][0]
acc = g["accessors"][primitive["attributes"]["POSITION"]]
view = g["bufferViews"][acc["bufferView"]]
assert acc["componentType"] == 5126 and acc["type"] == "VEC3"
origin = 28 + json_len + view.get("byteOffset", 0) + acc.get("byteOffset", 0)
corners = Counter()
for idx in range(acc["count"]):
    offset = origin + idx * view.get("byteStride", 12)
    x, y, z = struct.unpack_from("<fff", glb, offset)
    key = round(x, 3), round(z, 3)
    if key[0] in (-1.05, 2.05) and key[1] in (3.6, 10.5) and abs(y - 0.006) < 1e-6:
        corners[key] += 1
        struct.pack_into("<f", glb, offset + 4, 0.0)
assert corners == {(x, z): 3 for x in (-1.05, 2.05) for z in (3.6, 10.5)}, corners
# After undoing the lift, every source byte must be original (including other mesh channels).
assert sha256(glb).hexdigest() == "52145a591d0df1aefec7a58a5c703fc404136626aeef3070f4c2b88e1a7b649d"
print("SHOP_ENTRY_SOURCE 12/12 corners lifted; all other GLB bytes unchanged")
