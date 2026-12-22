"""Opt-in private, unrigged avatar display for the OROM Unreal editor preview."""
from dataclasses import dataclass, field
from pathlib import Path
import json
import math
import os
import struct
from tempfile import TemporaryDirectory

from panj_axes import landmark

MAX_BYTES = 48 * 1024 * 1024
MAX_TRIANGLES = 120_000


@dataclass(frozen=True)
class AvatarDisplay:
    data: bytes = field(repr=False)
    low: tuple
    high: tuple
    triangles: int


def _read_glb(data):
    if not 28 <= len(data) <= MAX_BYTES:
        raise ValueError("Avatar GLB is empty or exceeds the local display size limit.")
    magic, version, nbytes = struct.unpack_from("<4sII", data)
    json_size, json_tag = struct.unpack_from("<I4s", data, 12)
    end = 20 + json_size
    if (magic, version, nbytes, json_tag) != (b"glTF", 2, len(data), b"JSON") or end + 8 > len(data):
        raise ValueError("Expected a self-contained GLB 2.0 file.")
    bin_size, bin_tag = struct.unpack_from("<I4s", data, end)
    if bin_tag != b"BIN\x00" or end + 8 + bin_size != len(data):
        raise ValueError("Expected embedded mesh and texture data.")
    try:
        doc = json.loads(data[20:end])
    except (UnicodeError, ValueError):
        raise ValueError("Avatar GLB has an invalid scene schema.") from None
    return doc, bin_size


def _float_bounds(accessor):
    a, b = accessor["min"], accessor["max"]
    if not all(len(v) == 3 and all(isinstance(x, (int, float)) and math.isfinite(x) for x in v)
               for v in (a, b)) or any(lo > hi for lo, hi in zip(a, b)):
        raise ValueError("Avatar position bounds are invalid.")
    return a, b


def validate(data):
    """Require one baked static mesh in metre-sized Y-up glTF scene coordinates."""
    doc, bin_size = _read_glb(data)
    try:
        if doc.get("animations") or doc.get("skins") or doc.get("cameras") or doc.get("extensionsRequired"):
            raise ValueError("Flatten the avatar to one unrigged, unanimated GLB without required extensions.")
        (buffer,) = doc["buffers"]
        if "uri" in buffer or not 0 <= bin_size - buffer["byteLength"] <= 3:
            raise ValueError("External buffers are not supported.")
        views = doc["bufferViews"]
        for view in views:
            start = view.get("byteOffset", 0)
            if view["buffer"] != 0 or start < 0 or view["byteLength"] < 1 or start+view["byteLength"] > buffer["byteLength"]:
                raise ValueError("Invalid embedded GLB buffer view.")
        for image in doc.get("images", []):
            if ("uri" in image or image.get("mimeType") not in ("image/png", "image/jpeg")
                    or not 0 <= image.get("bufferView",-1) < len(views)):
                raise ValueError("Use embedded PNG or JPEG textures; no image sidecars.")
        scenes, nodes, meshes = (doc[key] for key in ("scenes", "nodes", "meshes"))
        (scene,), (node,), (mesh,) = scenes, nodes, meshes
        if scene.get("nodes") != [0] or doc.get("scene", 0) != 0 or node.get("mesh") != 0 or any(
                k in node for k in ("children", "skin", "camera", "matrix", "translation", "rotation", "scale")):
            raise ValueError("Apply all Blender transforms and export one joined mesh with no parent nodes.")
        accessors = doc["accessors"]
        def get_accessor(i, types, components):
            if not 0 <= i < len(accessors):
                raise ValueError("Invalid GLB accessor index.")
            a = accessors[i]
            if ("sparse" in a or not 0 <= a.get("bufferView",-1) < len(views)
                    or a["type"] not in types or a["componentType"] not in components
                    or not 0 < a["count"] <= MAX_TRIANGLES*3):
                raise ValueError("Unsupported or oversized avatar mesh accessor.")
            return a

        bounds=[]
        tris=0
        for primitive in mesh["primitives"]:
            if primitive.get("mode", 4) != 4 or "targets" in primitive:
                raise ValueError("Export only triangles and bake shape keys before export.")
            attrs = primitive["attributes"]
            pos = get_accessor(attrs["POSITION"], {"VEC3"}, {5126})
            bounds.append(_float_bounds(pos))
            size = (get_accessor(primitive["indices"], {"SCALAR"}, {5121,5123,5125})["count"]
                    if "indices" in primitive else pos["count"])
            if size % 3:
                raise ValueError("Avatar has an incomplete triangle.")
            tris += size//3
        if not 1 <= tris <= MAX_TRIANGLES:
            raise ValueError("Avatar exceeds the static-preview triangle budget or has no triangles.")
        low=tuple(min(lo[i] for lo,_ in bounds) for i in range(3))
        high=tuple(max(hi[i] for _,hi in bounds) for i in range(3))
        dims=[hi-lo for lo,hi in zip(low,high)]
        if (not .40 <= dims[1] <= 2.60 or not .07 <= dims[0] <= 2.80 or not .04 <= dims[2] <= 1.80
                or max(map(abs,(*low,*high))) > 5.):
            raise ValueError("Expected a metre-scale avatar with +Y up, close to its mesh origin.")
    except (KeyError, TypeError, ArithmeticError, IndexError, AttributeError):
        raise ValueError("Avatar GLB has an invalid scene schema.") from None
    return AvatarDisplay(data, low, high, tris)


def prepare(project, env=None):
    """Return None for normal/release builds; otherwise validate before modifying the editor."""
    env=os.environ if env is None else env
    choice=env.get("OROM_AVATAR_DISPLAY_GLB", "")
    if not choice.strip():
        return None
    project=Path(project).resolve()
    if any((p/".git").is_file() or (p/".git"/"HEAD").is_file() for p in (project,*project.parents)):
        raise ValueError("Private avatar preview requires a disposable Unreal project outside Git.")
    if os.getenv("CI") or env.get("CI"):
        raise ValueError("Private avatar preview is disabled in CI.")
    src=Path(choice).expanduser()
    if not src.is_absolute() or src.suffix.lower() != ".glb" or not src.is_file():
        raise ValueError("Provide a local absolute path to a private GLB.")
    if src.stat().st_size > MAX_BYTES:
        raise ValueError("Avatar GLB exceeds the local display size limit.")
    with src.open("rb") as f:
        data=f.read(MAX_BYTES+1)
    return validate(data)


def display_loc(plan, anchor_cm, yaw_deg):
    low,high=plan.low,plan.high
    neg_foot=(-(low[0]+high[0])/2.,-low[1],-(low[2]+high[2])/2.)
    return landmark(anchor_cm, neg_foot, yaw_deg)


def place(plan, import_mesh, place_mesh, anchor_cm, yaw_deg, axes):
    """Uses the same calibrated asset rotations as scenery; Walker remains the first-person pawn."""
    if plan is None:
        return None
    # Avoid embedding the original path and filename into .uasset import metadata.
    with TemporaryDirectory(prefix="orom-avatar-display-") as tmp:
        file=Path(tmp)/"orom_avatar_local_display.glb"
        file.write_bytes(plan.data)
        mesh=import_mesh(file)
    bounds=mesh.get_bounding_box()
    # A shift or scale mismatch must not turn into a floating display.
    for (i, sign), lo, hi in zip(axes,(bounds.min.x,bounds.min.y,bounds.min.z),
                               (bounds.max.x,bounds.max.y,bounds.max.z)):
        expected=sorted((100.*sign*plan.low[i],100.*sign*plan.high[i]))
        if max(abs(lo-expected[0]),abs(hi-expected[1]))>1.0:
            raise RuntimeError("Avatar native mesh pivot/scale does not match calibrated glTF import.")
    return place_mesh("OROM_Local_Avatar_Display",mesh,display_loc(plan,anchor_cm,yaw_deg),
                      yaw_deg,shadow=True,collides=False)
