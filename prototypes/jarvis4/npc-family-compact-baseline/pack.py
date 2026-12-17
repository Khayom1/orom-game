"""Lossless GLB transfer experiment: deduplicate exact embedded image bytes.
This is a build-time package, not a Godot importer or a runtime memory optimization.
"""
from __future__ import annotations

import argparse
import hashlib
import io
import json
from pathlib import Path
import re
import struct
import zipfile

FORMAT = "orom.npc.shared-glb-transfer/1"
MAX_FILE = 256 * 1024 * 1024
MAX_TOTAL = 1024 * 1024 * 1024
HEX = re.compile(r"[0-9a-f]{64}")
NAME = re.compile(r"[a-zA-Z0-9_-]+\.glb")

def require(ok, message):
    if not ok:
        raise ValueError(message)

def sha(v):
    return hashlib.sha256(v).hexdigest()

def embedded_ranges(glb, *, all_views=False):
    require(20 <= len(glb) <= MAX_FILE, "unexpected GLB size")
    tag, v, n = struct.unpack_from("<4sII", glb)
    require((tag, v, n) == (b"glTF", 2, len(glb)), "GLB header mismatch")
    jn, jt = struct.unpack_from("<I4s", glb, 12)
    require(jt == b"JSON" and jn % 4 == 0 and 28 + jn <= n, "bad JSON chunk")
    g = json.loads(glb[20:20+jn])
    bn, bt = struct.unpack_from("<I4s", glb, 20+jn)
    start = 28+jn
    require(bt == b"BIN\x00" and bn % 4 == 0 and start+bn == n, "unsupported GLB chunks")
    buf = g.get("buffers", [])
    require(len(buf) == 1 and "uri" not in buf[0] and
            type(buf[0].get("byteLength")) is int and 0 <= bn-buf[0]["byteLength"] <= 3,
            "external/multiple/invalid buffers")
    views = g.get("bufferViews", [])
    found = {}
    for im in g.get("images", []):
        ind = im.get("bufferView", -1)
        require("uri" not in im and type(ind) is int and 0 <= ind < len(views), "external/invalid image")
        vv = views[ind]
        lo, count = vv.get("byteOffset", 0), vv.get("byteLength")
        require(vv.get("buffer", 0) == 0 and type(lo) is int and type(count) is int
                and lo >= 0 and count > 0 and lo+count <= buf[0]["byteLength"], "invalid image byte range")
        span = (start+lo, start+lo+count)
        mt = im.get("mimeType")
        header = glb[span[0]: min(span[1],span[0]+12)]
        validators = {
            "image/png": header.startswith(b"\x89PNG\r\n\x1a\n"),
            "image/jpeg": header.startswith(b"\xff\xd8\xff"),
            "image/ktx2": header.startswith(b"\xabKTX 20\xbb\r\n\x1a\n"),
            "image/webp": header.startswith(b"RIFF") and header[8:12] == b"WEBP",
        }
        require(validators.get(mt, False), "unsupported/inconsistent image")
        found[span] = None
    if all_views:
        # Sharing is an opt-in, literal-byte transport operation. Never cut through
        # intersecting views or try to deduplicate an attribute's decoded values.
        spans = {}
        for vv in views:
            lo, count = vv.get("byteOffset",0), vv.get("byteLength")
            require(vv.get("buffer",0)==0 and type(lo) is int and type(count) is int and
                    lo>=0 and count>0 and lo+count<=buf[0]["byteLength"],"invalid buffer-view region")
            spans[(start+lo,start+lo+count)] = None
        result = sorted(spans)
    else:
        result = sorted(found)
    for a, b in zip(result,result[1:]):
        require(a[1] <= b[0],"overlapping image regions")
    return result

def append(z, name, data):
    info = zipfile.ZipInfo(name, date_time=(1980,1,1,0,0,0))
    info.compress_type = zipfile.ZIP_DEFLATED
    info.external_attr = 0o100644 << 16
    z.writestr(info, data, compress_type=zipfile.ZIP_DEFLATED, compresslevel=6)

def build(originals, *, share_repeated_views=False):
    require(bool(originals) and all(NAME.fullmatch(n) for n in originals), "unsafe or empty file set")
    require(sum(map(len, originals.values())) <= MAX_TOTAL, "input too large")
    old = io.BytesIO()
    compact = io.BytesIO()
    pool = {}
    imports = []
    image_pool = {}
    embedded_count = 0
    embedded_bytes = 0
    share_keys = set()
    shared_geometry_views = 0
    if share_repeated_views:
        occurrences = {}
        for name,glb in originals.items():
            imgs = set(embedded_ranges(glb))
            for lo,hi in embedded_ranges(glb,all_views=True):
                if hi-lo>=512 and (lo,hi) not in imgs:
                    occurrences.setdefault(sha(glb[lo:hi]),set()).add(name)
        share_keys = {key for key, files in occurrences.items() if len(files)>=2}
    with zipfile.ZipFile(old, "w") as oldz, zipfile.ZipFile(compact, "w") as newz:
        for name, glb in sorted(originals.items()):
            append(oldz, name, glb)
            images = set(embedded_ranges(glb))
            ranges = sorted(images)
            if share_repeated_views:
                ranges = [(lo,hi) for lo,hi in embedded_ranges(glb,all_views=True)
                          if (lo,hi) in images or sha(glb[lo:hi]) in share_keys]
            segments = []
            identity = []
            cursor = 0
            for lo, hi in ranges:
                gap = glb[cursor:lo]
                payload = glb[lo:hi]
                identity.append(gap)
                key = sha(payload)
                if key in pool:
                    require(pool[key] == payload, "digest collision")
                else:
                    pool[key] = payload
                # Legacy segment key names are retained for reader interoperability;
                # the archive pools opaque bytes and validates every reconstructed GLB.
                segments.append({"gap": len(gap), "image": key})
                cursor = hi
                if (lo,hi) in images:
                    embedded_count += 1
                    embedded_bytes += hi-lo
                    image_pool[key] = hi-lo
                else:
                    shared_geometry_views += 1
            identity.append(glb[cursor:])
            append(newz, "geometry/"+name, b"".join(identity))
            imports.append({"name":name,"n":len(glb),"sha256":sha(glb),"segments":segments})
        for key, img in sorted(pool.items()):
            append(newz,"images/"+key,img)
        append(newz, "manifest.json",json.dumps({"schema":FORMAT,"objects":imports},
              sort_keys=True,separators=(",",":")).encode())
    oldraw, newraw = old.getvalue(), compact.getvalue()
    recovered = restore(newraw)
    require(originals == recovered, "roundtrip mismatch")
    return newraw, {
        "schema":FORMAT,"source_files":[{k:v for k,v in r.items() if k!="segments"} for r in imports],
        "raw_input_bytes":sum(map(len,originals.values())),
        "naive_zip_bytes":len(oldraw),"shared_zip_bytes":len(newraw),
        "difference_bytes":len(oldraw)-len(newraw),
        "embedded_image_slots":embedded_count,"unique_image_payloads":len(image_pool),
        "embedded_image_bytes":embedded_bytes,"unique_image_bytes":sum(image_pool.values()),
        "shared_geometry_view_slots":shared_geometry_views,"unique_shared_geometry_views":len(share_keys),
        "mode":"images-and-repeated-buffer-views" if share_repeated_views else "embedded-images-only",
        "all_reconstructed_bytes_identical":True,"whole_zip_sha256":sha(newraw),
        "out_of_scope":["asset_approval","changed_mesh_or_skin","resident_ram_or_vram","game_package","fps","physics_simulation"],
    }

def restore(payload):
    output = {}
    with zipfile.ZipFile(io.BytesIO(payload), "r") as z:
        inventory = z.infolist()
        names = [x.filename for x in inventory]
        require(len(set(names)) == len(inventory) and len(inventory) < 20000 and
                all(i.file_size <= MAX_FILE for i in inventory) and
                sum(i.file_size for i in inventory) <= MAX_TOTAL, "duplicate or oversized archive")
        require("manifest.json" in names, "manifest missing")
        m = json.loads(z.read("manifest.json"))
        require(m.get("schema") == FORMAT, "bad manifest schema")
        total = 0
        for item in m["objects"]:
            name, size, digest = item["name"], item["n"], item["sha256"]
            require(type(name) is str and NAME.fullmatch(name) and name not in output
                    and type(size) is int and 0 < size <= MAX_FILE
                    and type(digest) is str and HEX.fullmatch(digest),"invalid object record")
            total += size
            require(total <= MAX_TOTAL, "too much restored output")
            geom = z.read("geometry/"+name)
            parts, cursor, produced = [], 0, 0
            for seg in item["segments"]:
                gap, key = seg["gap"], seg["image"]
                require(type(gap) is int and 0 <= gap <= len(geom)-cursor
                        and type(key) is str and HEX.fullmatch(key),"invalid segment")
                img = z.read("images/"+key)
                require(sha(img)==key,"corrupted image")
                produced += gap + len(img)
                require(produced <= size,"segment overflow")
                parts.extend((geom[cursor:cursor+gap],img))
                cursor += gap
            require(produced+len(geom)-cursor == size,"reconstructed file size mismatch")
            parts.append(geom[cursor:])
            raw = b"".join(parts)
            require(sha(raw) == digest,"reconstructed file digest mismatch")
            embedded_ranges(raw)
            output[name] = raw
        require(output,"empty package")
    return output

if __name__ == "__main__":
    p = argparse.ArgumentParser()
    p.add_argument("--out",type=Path,required=True)
    p.add_argument("--report",type=Path,required=True)
    p.add_argument("--share-repeated-views",action="store_true")
    p.add_argument("assets",type=Path,nargs="+")
    a=p.parse_args()
    require(len(set(x.name for x in a.assets))==len(a.assets),"duplicate input names")
    require(sum(x.stat().st_size for x in a.assets)<=MAX_TOTAL,"input too large")
    package,report=build({x.name:x.read_bytes() for x in a.assets},share_repeated_views=a.share_repeated_views)
    with a.out.open("xb") as f:
        f.write(package)
    with a.report.open("x",encoding="utf-8") as f:
        json.dump(report,f,sort_keys=True,indent=2)
        f.write("\n")
