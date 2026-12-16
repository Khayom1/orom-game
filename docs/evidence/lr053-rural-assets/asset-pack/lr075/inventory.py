"""Inspect OROM's restricted authoring subset of glTF; not a general loader."""
import io
import json
import struct
import hashlib
from pathlib import Path
from dataclasses import dataclass

import numpy as np
from PIL import Image, ImageDraw

ART = Path("assets/rural/reference_pack_lr053")
VIEWS = ((4, 17), (64, 29), (124, 17), (184, 29), (244, 17), (304, 29))
D = Path(__file__).resolve().parent
TAGS = {"64": ["", "lr061/stone", "lr061/orchard", "lr061/riverside", "lr061/props",
               "lr061/timber"], "71": ["lr071"], "72": ["lr072"],
        "73c": ["lr073/courtyard"], "73u": ["lr073/utility"], "74": ["lr074"]}
FREQUENCIES = {"64": 104, "71": 6, "72": 24, "73c": 16, "73u": 16}


def require(ok, problem):
    if not ok:
        raise ValueError(problem)


def digest(b):
    return hashlib.sha256(b).hexdigest()


def norm(a):
    return a/np.linalg.norm(a, axis=-1, keepdims=True)


def linear(data):
    q = np.asarray(data, dtype=np.float32)/255
    return np.where(q <= .04045, q/12.92, ((q+.055)/1.055)**2.4)


def camera(az, el):
    a, e = np.deg2rad([az, el])
    eye = np.array([np.sin(a)*np.cos(e), np.sin(e), np.cos(a)*np.cos(e)])
    right = norm(np.cross([0, 1, 0], eye))
    return np.column_stack((right, -np.cross(eye, right), eye))


@dataclass
class Model:
    points: np.ndarray
    normals: np.ndarray
    colors: np.ndarray
    faces: np.ndarray
    uv: np.ndarray | None
    texture: np.ndarray | None
    image: bytes | None
    two_sided: bool


def inspect(raw):
    require(struct.unpack_from("<4sII", raw) == (b"glTF", 2, len(raw)), "invalid GLB header")
    n, j = struct.unpack_from("<I4s", raw, 12)
    require(j == b"JSON", "missing JSON")
    spec = json.loads(raw[20:20+n])
    require(struct.unpack_from("<I4s", raw, 20+n) == (len(raw)-28-n, b"BIN\0"), "BIN extent")
    buf = memoryview(raw)[28+n:]
    require(len(spec["nodes"]) == len(spec["meshes"]) == 1 and spec["nodes"][0].get("mesh") == 0
            and set(spec["nodes"][0]).issubset({"name", "mesh"}), "standalone mesh only")

    def view(i):
        v = spec["bufferViews"][i]
        lo = v.get("byteOffset", 0)
        hi = lo+v["byteLength"]
        require(v["buffer"] == 0 and "byteStride" not in v and 0 <= lo < hi <= len(buf), "buffer view")
        return buf[lo:hi]

    def read(i, size):
        a = spec["accessors"][i]
        kind = {5121: "u1", 5123: "<u2", 5126: "<f4"}[a["componentType"]]
        require(a["type"] == ["SCALAR", "VEC2", "VEC3", "VEC4"][size-1], "width")
        v = np.frombuffer(view(a["bufferView"]), kind, count=a["count"]*size,
                          offset=a.get("byteOffset", 0)).reshape(-1, size)
        require(np.isfinite(v).all(), "non-finite array")
        return v/np.iinfo(v.dtype).max if a.get("normalized", False) else v

    p, = spec["meshes"][0]["primitives"]
    require(p.get("mode", 4) == 4, "triangles only")
    a = p["attributes"]
    pos, nrm, col = read(a["POSITION"], 3), read(a["NORMAL"], 3), read(a["COLOR_0"], 4)
    tri = read(p["indices"], 1).reshape(-1, 3)
    require(len(pos) == len(nrm) == len(col) and tri.dtype == np.uint16 and tri.max() < len(pos), "indices")
    require(np.all((0 <= col) & (col <= 1)) and np.all(col[:, 3] == 1), "non-opaque vertex")
    require(np.max(np.abs(np.linalg.norm(nrm, axis=-1)-1)) < .001, "normal length")
    require(-.04 < pos[:, 1].min() < .01 and 0 < np.ptp(pos, axis=0).min()
            and np.ptp(pos, axis=0).max() < 14, "scale or contact plane")
    mat = spec["materials"][p["material"]]
    require(mat.get("alphaMode", "OPAQUE") == "OPAQUE",
            "opaque material expected")
    tex = mat["pbrMetallicRoughness"].get("baseColorTexture")
    uv = image = bitmap = None
    if tex is not None:
        uv = read(a["TEXCOORD_0"], 2)
        require(len(uv) == len(pos) and uv.min() >= 0 and uv.max() <= 1, "UV range")
        d = uv[tri[:, 1:]] - uv[tri[:, 0:1]]
        require(np.min(np.abs(d[:, 0, 0]*d[:, 1, 1] - d[:, 0, 1]*d[:, 1, 0])) > 1e-10, "collapsed UV")
        ref = spec["images"][spec["textures"][tex["index"]]["source"]]
        require("uri" not in ref and ref["mimeType"] == "image/png", "external texture")
        image = bytes(view(ref["bufferView"]))
        with Image.open(io.BytesIO(image)) as m:
            require(m.size == (128, 64), "unexpected atlas dimensions")
            bitmap = linear(m.convert("RGB"))
    else:
        require(not spec.get("images") and "TEXCOORD_0" not in a, "unaccounted texture")
    return Model(pos, nrm, col[:, :3], tri, uv, bitmap, image, mat.get("doubleSided", False))


def coverage(pair, view, size=240):
    basis = camera(*view)[:, :2]
    pts = np.concatenate([m.points for m in pair]) @ basis
    center = (pts.min(0)+pts.max(0))*.5
    scale = (size-8)/np.ptp(pts, axis=0).max()
    masks = []
    for m in pair:
        xy = np.rint((m.points@basis-center)*scale + size*.5).astype(int)
        image = Image.new("1", (size, size))
        pen = ImageDraw.Draw(image)
        for coords in xy[m.faces].reshape(-1, 6).tolist():
            pen.polygon(coords, fill=1)
        masks.append(np.array(image))
    a, b = masks
    return round(np.sum(a & b)/np.sum(a | b), 4)


def load(roots, check=None):
    files = {}
    models = {}
    items = {}
    embedded = []
    for tag, count in FREQUENCIES.items():
        paths = sorted(p for sub in TAGS[tag] for p in (roots[tag]/ART/sub).glob("*.glb"))
        require(len(paths) == count, f"wrong file count for {tag}: {len(paths)}")
        for p in paths:
            k, lod = p.stem.rsplit("_", 1)
            require(lod in ("near", "far") and (k, lod) not in models, f"wrong ID {p}")
            b = p.read_bytes()
            path = p.relative_to(roots[tag]).as_posix()
            files[path] = digest(b)
            if check is not None:
                require(check.get(path) == files[path], "pin mismatch: "+path)
            m = inspect(b)
            models[k, lod] = m
            if m.image is not None:
                embedded.append(m.image)
            entry = items.setdefault(k, dict(group=tag))
            entry[lod] = dict(path=path, bytes=len(b), triangles=len(m.faces), vertices=len(m.points),
                              span=np.ptp(m.points.astype(float), axis=0).round(4).tolist(),
                              uv=m.uv is not None, double_sided=m.two_sided, embedded_bytes=len(m.image or b""))
    for k, v in items.items():
        require(v["near"]["triangles"] > v["far"]["triangles"], "not a lighter mesh: "+k)
        pair = [models[k, lod] for lod in ("near", "far")]
        v["overlap"] = [float(coverage(pair, cam)) for cam in VIEWS]
        v["minimum"] = min(v["overlap"])
        v["height_delta"] = round(abs(v["near"]["span"][1]-v["far"]["span"][1]), 4)
    atlas = ART/"lr071/panj_study_atlas.png"
    original = (roots["71"]/atlas).read_bytes()
    require(len(embedded) == 3 and all(img == original for img in embedded), "atlas identity")
    files[atlas.as_posix()] = digest(original)
    textures, maps = {}, {}
    loc = ART/"lr074"
    src = (roots["74"]/loc/"inventory.json").read_bytes()
    files[(loc/"inventory.json").as_posix()] = digest(src)
    for item in json.loads(src)["materials"]:
        k = item["id"]
        masks = []
        textures[k] = item
        tile = {}
        for role in ("albedo", "normal", "roughness"):
            ref = item["maps"][role]
            require(ref["file"] == f"{k}_{role}.png" and "/" not in k, "bad map name")
            p = loc/ref["file"]
            raw = (roots["74"]/p).read_bytes()
            files[p.as_posix()] = digest(raw)
            require(ref["bytes"] == len(raw) and ref["sha256"] == digest(raw), "map identity")
            with Image.open(io.BytesIO(raw)) as im:
                require(im.size == (256,256) and im.mode == ("L" if role == "roughness" else "RGB"), "tile format")
                a = np.array(im).astype(np.float32)
            for axis in (0, 1):
                d = np.moveaxis(a, axis, 0)
                masks.append(float(np.abs(d[0]-d[-1]).mean()/np.abs(np.diff(d, axis=0)).mean()))
            tile[role] = a
        item["max_step_ratio"] = round(max(masks), 4)
        require(item["max_step_ratio"] < 1.5, "tile wrap")
        maps[k] = (linear(tile["albedo"]), norm(tile["normal"]/127.5-1),
                   tile["roughness"]/255, item["repeat_metres"])
    require(len(textures) == 8 and len(files) == 192 and len(set(files.values())) == len(files), "input count")
    if check is not None:
        require(files == check, "input set changed")
    return models, maps, dict(items=items, terrain=textures, files=files, bearings=VIEWS,
                             atlas_source_bytes=len(original), embedded_bytes=sum(map(len, embedded)))
