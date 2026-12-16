#!/usr/bin/env python3
"""LR130 standalone Godot import/CPU regression; optional surfaceless GLES witness."""
from __future__ import annotations

import argparse
from hashlib import sha256
import json
import math
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess
import sys
from tempfile import TemporaryDirectory

from fixtures import SIZE, KINDS, atlas, png, ktx_raw_uint, ktx_etc2_rgba8, ktx_astc_ldr

HERE = Path(__file__).resolve().parent
GODOT_SHA = "f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
OWNER_COMMIT = "fa0ea686c45de4ea5f77693e38ef92ba97e20064"
ART_COMMIT = "b6a011458cda6d88faa7b4540b2dc9a8e040f846"
ART_PATH = "prototypes/jarvis3/j3-lr127-rural-fleet/lanes/art_revision/vehicle-art-manifest.json"
ART_SHA = "221e79bcb614a50713a6397302c5c8c8dece62bdecea93dc0b7ff1a3696634e1"
PROFILES = {
    "lossless": (0, False, ""),
    "uncompressed": (3, False, ""),
    "etc2": (2, False, ".etc2"),
    "astc": (2, True, ".astc"),
}
DESKTOP_COMPANIONS = {"desktop_s3tc": ("etc2", ".s3tc"), "desktop_bptc": ("astc", ".bptc")}
FORMATS_AND_UNITS = {  # Image.Format label, block width/height, bytes per block/pixel
    "opaque_etc2": ("ETC2_RGB8", 4, 8), "alpha_etc2": ("ETC2_RGBA8", 4, 16),
    "opaque_astc": ("ASTC_4x4", 4, 16), "alpha_astc": ("ASTC_4x4", 4, 16),
    "opaque_desktop_s3tc": ("DXT1_RGB8", 4, 8), "alpha_desktop_s3tc": ("DXT5_RGBA8", 4, 16),
    "opaque_desktop_bptc": ("BPTC_RGBA", 4, 16), "alpha_desktop_bptc": ("BPTC_RGBA", 4, 16),
    "ktx2_etc2_rgba8": ("ETC2_RGBA8", 4, 16), "ktx2_astc_ldr": ("ASTC_4x4", 4, 16),
    "ktx2_rgba8_uint": ("RGBA8", 1, 4),
    **{f"{kind}_{mode}": ("RGBA8", 1, 4) for kind in KINDS for mode in ("lossless", "uncompressed")},
}
ROLES = {"body_near", "body_far", "interior_near", "wheel_near", "wheel_far"}
MODELS = {"daewoo_nexia", "lada_niva_4x4", "mercedes_s_class_1999", "opel_astra_g",
          "toyota_prado_120", "vaz_2106", "vaz_2107", "vaz_2110"}


def need(condition, reason: str) -> None:
    if not condition:
        raise ValueError(reason)


def sha(data: bytes) -> str:
    return sha256(data).hexdigest()


def encoded(data) -> bytes:
    return (json.dumps(data, indent=2, sort_keys=True, allow_nan=False) + "\n").encode()


def art_audit(git_dir: Path, path: Path) -> dict:
    locked = subprocess.check_output(["git", f"--git-dir={git_dir}", "show", f"{ART_COMMIT}:{ART_PATH}"])
    local = (path / "manifest.json").read_bytes()
    need(locked == local and sha(locked) == ART_SHA, "generated art manifest does not match pinned sanitized art")
    manifest = json.loads(locked)
    need(manifest["external_textures"] == 0 and set(manifest["models"]) == MODELS,
         "unexpected source art scope")
    roles = set()
    materials = buffers = 0
    for key, model in manifest["models"].items():
        need(set(model["files"]) == ROLES, f"unexpected art roles {key}")
        for role, row in model["files"].items():
            target = f"{key}/{role}.gltf"
            need(row["path"] == "res://generated/" + target and target not in roles, "unexpected path or duplicate role")
            data = (path / target).read_bytes()
            need(len(data) == row["bytes"] and sha(data) == row["sha256"], f"art integrity {target}")
            raw = json.loads(data)
            need(not raw.get("images") and not raw.get("textures"), f"texture/image appeared in {target}")
            need(not any("texture" in s.lower() for s in walk_keys(raw.get("materials", []))),
                 f"material texture slot appeared in {target}")
            materials += len(raw.get("materials", []))
            for b in raw["buffers"]:
                need(b["uri"].startswith("data:application/octet-stream;base64,"),
                     f"nonembedded geometry buffer in {target}")
                buffers += 1
            roles.add(target)
    need(len(roles) == 40 and buffers == 40 and materials > 0, "unexpected locked art composition")
    return {"commit": ART_COMMIT, "manifest_git_path": ART_PATH, "sha256": ART_SHA,
            "model_count": len(MODELS), "reverified_gltf_role_files": len(roles),
            "texture_entries": 0, "image_entries": 0, "external_texture_bytes": 0,
            "authored_material_slots": materials, "embedded_geometry_buffers_not_textures": buffers,
            "production_texture_savings_bytes": 0, "production_texture_settings_changed": False}


def walk_keys(o):
    if isinstance(o, list):
        for item in o:
            yield from walk_keys(item)
    if isinstance(o, dict):
        for k, value in o.items():
            yield k
            yield from walk_keys(value)


def subprocess_env(path: Path) -> dict:
    env = dict(os.environ, HOME=str(path), GODOT_SILENCE_ROOT_WARNING="1")
    for key in ("XDG_RUNTIME_DIR", "XDG_CONFIG_HOME", "XDG_CACHE_HOME", "XDG_DATA_HOME"):
        d = path / key
        d.mkdir(mode=0o700, parents=True)
        env[key] = str(d)
    return env


def run_godot(godot: Path, project: Path, env: dict, *args, rejects: bool = False) -> None:
    r = subprocess.run([str(godot), "--headless", "--path", str(project), *args],
                       env=env, capture_output=True, text=True, timeout=90)
    combined = r.stdout + r.stderr
    # Our named negative controls must trigger exactly the two expected KTX loader failures.
    errlines = [line for line in combined.splitlines() if "ERROR:" in line]
    if r.returncode or any("SCRIPT ERROR" in s or "Parse Error" in s for s in errlines):
        raise ValueError(f"Godot {args} failed:\n{combined[-6000:]}")
    if rejects:
        expected_errors = {
            "ERROR: Unsupported array KTX texture file.": 1,
            "ERROR: Invalid or unsupported KTX texture file.": 1,
            'ERROR: Condition "err" is true. Returning: Ref<Image>()': 2,
            'ERROR: Condition "image.is_null()" is true. Returning: ERR_PARSE_ERROR': 2,
        }
        need(len(errlines) == sum(expected_errors.values()) and
             all(errlines.count(line) == n for line, n in expected_errors.items()),
             f"unexpected native rejection logs:\n{combined[-6500:]}")
    else:
        need(not errlines, f"Godot {args} errors:\n{combined[-6500:]}")


def step_sizes(w: int, h: int, mips: int, unit: int, block_size: int = 1) -> list[int]:
    need(w >= 1 and h >= 1 and 0 <= mips <= max(w, h).bit_length() - 1, "invalid mip dimensions")
    result = []
    for _ in range(mips + 1):
        result.append(((w + block_size - 1) // block_size) * ((h + block_size - 1) // block_size) * unit)
        w, h = max(1, w // 2), max(1, h // 2)
    return result


def ctex_levels(path: Path, unit: int) -> list[bytes]:
    data = path.read_bytes()
    magic, version, width, height = struct.unpack_from("<4s3I", data, 0)
    kind, w, h, mips, _fmt = struct.unpack_from("<I2H2I", data, 36)
    need(magic == b"GST2" and version == 1 and (width, height) == (w, h) == (SIZE, SIZE)
         and kind == 0 and mips == 7, "compressed .ctex envelope changed: " + path.name)
    sizes = step_sizes(w, h, mips, unit, 4)
    offset = 52
    levels = []
    for length in sizes:
        levels.append(data[offset:offset + length])
        offset += length
    need(len(data) == offset, "truncated or trailing .ctex: " + path.name)
    return levels


def color_metrics(reference: bytes, got: bytes) -> dict:
    need(len(reference) == len(got) > 0 and len(got) % 4 == 0, "metric buffer size mismatch")
    n = len(got) // 4
    sum_rgb = sum_rgb2 = sum_a = n_a128_flip = sum_vis = n_vis = max_rx = max_ax = 0
    for off in range(0, len(got), 4):
        delta = [abs(reference[off + c] - got[off + c]) for c in range(4)]
        dr, dg, db, da = delta
        rgb = dr + dg + db
        sum_rgb += rgb
        sum_rgb2 += dr * dr + dg * dg + db * db
        sum_a += da
        max_rx = max(max_rx, dr, dg, db)
        max_ax = max(max_ax, da)
        n_a128_flip += (reference[off + 3] >= 128) != (got[off + 3] >= 128)
        if reference[off + 3] >= 128:
            n_vis += 1
            sum_vis += rgb
    return {"pixels": n, "rgb_mae_codepoints": round(sum_rgb / (n * 3), 5),
            "alpha_mae_codepoints": round(sum_a / n, 5), "rgb_max_error_codepoints": max_rx,
            "alpha_max_error_codepoints": max_ax, "alpha_128_changed_pixels": n_a128_flip,
            "source_alpha_ge_128_pixels": n_vis, "rgb_mae_visible_codepoints": round(sum_vis / (n_vis * 3), 5) if n_vis else None,
            "rgb_psnr_db": round(10 * math.log10((255 * 255 * n * 3) / sum_rgb2), 5) if sum_rgb2 else None}


def cut_levels(data: bytes, sizes: list[int]) -> list[bytes]:
    need(sum(sizes) == len(data), "level sizes do not match payload")
    result = []
    offset = 0
    for s in sizes:
        result.append(data[offset:offset + s])
        offset += s
    return result


def _profile_source(name: str, compress_mode: int, high_quality: bool) -> str:
    return f"""[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="res://atlas/{name}.png"

[params]

compress/mode={compress_mode}
compress/high_quality={str(high_quality).lower()}
compress/normal_map=2
mipmaps/generate=true
mipmaps/limit=-1
process/fix_alpha_border=false
process/premult_alpha=false
detect_3d/compress_to=0
"""


def cold_run(godot: Path, root: Path, egl: bool) -> tuple[dict, dict | None]:
    project = root / "project"
    project.mkdir(parents=True)
    for p in ("project.godot", "probe.gd"):
        shutil.copyfile(HERE / p, project / p)
    for p in ("atlas", "containers", "decoded"):
        (project / p).mkdir()
    env = subprocess_env(root / "home")
    cases = []
    pngs = {}
    for kind in KINDS:
        raw = atlas(kind)
        pngs[kind] = png(raw)
        for mode, (m, q, _) in PROFILES.items():
            name = f"{kind}_{mode}"
            target = project / "atlas" / (name + ".png")
            target.write_bytes(pngs[kind])
            target.with_suffix(".png.import").write_text(_profile_source(name, m, q))
    run_godot(godot, project, env, "--editor", "--import")
    all_files = list((project / ".godot" / "imported").glob("*.ctex"))
    need(len(all_files) == len(KINDS) * (len(PROFILES) + len(DESKTOP_COMPANIONS)), f"unexpected variant count {len(all_files)}")
    compressed = {}
    for kind in KINDS:
        for mode, (_, _, suffix) in PROFILES.items():
            key = f"{kind}_{mode}"
            match = [x for x in all_files if re.fullmatch(re.escape(key + ".png-") + "[0-9a-f]{32}" +
                                                          re.escape(suffix + ".ctex"), x.name)]
            need(len(match) == 1, "exact required .ctex variant absent: " + key)
            file = match[0]
            cases.append({"id": key, "path": str(file.relative_to(project)), "source": "ctex", "malformed": False})
            if mode in ("etc2", "astc"):
                compressed[key] = ctex_levels(file, 8 if (kind, mode) == ("opaque", "etc2") else 16)
    for kind in KINDS:
        for mode, (trigger, suffix) in DESKTOP_COMPANIONS.items():
            name = f"{kind}_{trigger}"
            match = [x for x in all_files if re.fullmatch(re.escape(name + ".png-") + "[0-9a-f]{32}" +
                                                         re.escape(suffix + ".ctex"), x.name)]
            need(len(match) == 1, "Linux desktop fallback .ctex variant absent: " + name)
            cases.append({"id": f"{kind}_{mode}", "path": str(match[0].relative_to(project)),
                          "source": "ctex", "malformed": False})
    ktx_cases = {
        "ktx2_rgba8_uint": (ktx_raw_uint(atlas("alpha")), False),
        "ktx2_etc2_rgba8": (ktx_etc2_rgba8(compressed["alpha_etc2"]), False),
        "ktx2_astc_ldr": (ktx_astc_ldr(compressed["alpha_astc"]), False),
        "reject_ktx2_array": (ktx_raw_uint(atlas("alpha"), layers=2), True),
        "reject_ktx2_bad_identifier": (b"!" + ktx_raw_uint(atlas("alpha"))[1:], True),
    }
    for key, (b, reject) in ktx_cases.items():
        path = f"containers/{key}.ktx2"
        (project / path).write_bytes(b)
        cases.append({"id": key, "path": path, "source": "ktx2", "malformed": reject})
    (project / "cases.json").write_bytes(encoded(cases))
    run_godot(godot, project, env, "--script", "res://probe.gd", rejects=True)
    native = json.loads((project / "native-probe.json").read_bytes())
    need(native["godot_version"] == "4.6.3-stable (official)" and
         native["display_driver"] == "headless" and not native["faults"] and
         native["recognized_ktx2_texture_extension"], "native execution markers wrong")
    all_decoded = {}
    for case in cases:
        key = case["id"]
        row = native["rows"][key]
        source_file = (project / case["path"]).read_bytes()
        row["container_bytes"] = len(source_file)
        row["container_sha256"] = sha(source_file)
        if case["malformed"]:
            need(row["native_error"] == 43 and row["empty"], "bad fixture was accepted " + key)
            row["observed_native_rejection"] = {
                "reject_ktx2_array": "unsupported 2D array; use a separate plain 2D asset",
                "reject_ktx2_bad_identifier": "invalid or unsupported container identifier",
            }[key]
            continue
        rgba = (project / "decoded" / (key + ".rgba")).read_bytes()
        packed = (project / "decoded" / (key + ".payload")).read_bytes()
        need(row["width"] == SIZE == row["height"] and len(packed) == row["native_payload_bytes"] and
             len(rgba) == row["rgba_decode_bytes"], "decoder geometry/payload changed " + key)
        fmt, block, unit = FORMATS_AND_UNITS[key]
        need(row["format"] == fmt and row["compressed"] == (block != 1), "wrong format, not implicit fallback: " + key)
        sizes = step_sizes(SIZE, SIZE, row["mipmaps_after_base"], unit, block)
        offsets = row["native_mip_offsets_with_end"]
        need([j - i for i, j in zip(offsets, offsets[1:])] == sizes and offsets[0] == 0
             and offsets[-1] == len(packed), "wrong native mip layout: " + key)
        all_decoded[key] = rgba
        row["rgba_decode_sha256"] = sha(rgba)
        row["native_payload_sha256"] = sha(packed)
        if key in compressed:
            need(b"".join(compressed[key]) == packed, "import block payload differs from native loader")
        if case["source"] == "ctex":
            row["source_png_bytes"] = len(pngs[key.split("_", 1)[0]])
            row["profile"] = key.split("_", 1)[1]
            row["atlas"] = key.split("_", 1)[0]
            row["mips_as_configured"] = row["mipmaps_after_base"] == 7
            need(row["mips_as_configured"], "incomplete native mip chain " + key)
            if row["compressed"]:
                need(row["container_bytes"] - row["native_payload_bytes"] == 52, "unexpected .ctex overhead")
        else:
            row["atlas"] = "alpha"
            row["profile"] = "ktx2"
            need(row["resource_loader_same_native_data"], "Godot KTX API parity absent")
    for row_id, row in native["rows"].items():
        if row_id.startswith("reject_"):
            continue
        sizes = step_sizes(SIZE, SIZE, row["mipmaps_after_base"], 4)
        source = all_decoded[row["atlas"] + "_uncompressed"][:sum(sizes)]
        actual = all_decoded[row_id]
        need(source[:SIZE * SIZE * 4] == atlas(row["atlas"]), "native raw base differs from generator")
        row["mip_fidelity"] = [color_metrics(ref, out) for ref, out in zip(cut_levels(source, sizes),
                                                                         cut_levels(actual, sizes), strict=True)]
        row["mip_sizes_rgba8"] = sizes
        if row_id.endswith(("uncompressed", "lossless", "uint")):
            need(source == actual, "lossless path differs: " + row_id)
    for attr in ("etc2_rgba8", "astc_ldr"):
        counterpart = "alpha_etc2" if attr == "etc2_rgba8" else "alpha_astc"
        row_id = "ktx2_" + attr
        need(all_decoded[row_id] == all_decoded[counterpart] and
             native["rows"][row_id]["native_payload_sha256"] ==
             native["rows"][counterpart]["native_payload_sha256"],
             "KTX2 wrapper changed compressed payload/decode: " + attr)
    # These are intentionally broad detached regression guards, not an art or device approval.
    for k in ("opaque_astc", "alpha_astc", "opaque_etc2", "alpha_etc2"):
        m = native["rows"][k]["mip_fidelity"][0]
        need(0 < m["rgb_mae_codepoints"] < (5 if "astc" in k else 15), "codec fidelity smoke guard failed: " + k)
        need(m["alpha_mae_codepoints"] < 3 and m["alpha_128_changed_pixels"] < 512,
             "codec alpha smoke guard failed: " + k)
    native["fixture"] = {"size_px": [SIZE, SIZE], "source": "integer-only original synthetic RGBA8 atlas",
                         "kind_ids": list(KINDS), "rgba_source_sha256": {k: sha(atlas(k)) for k in KINDS},
                         "png_source_sha256": {k: sha(v) for k, v in pngs.items()},
                         "cpu_software_decoder_only": True, "device_gpu_checked": False}
    graphics = None
    if egl:
        from egl_compare import exercise
        graphics = exercise(compressed, all_decoded)
    return native, graphics


def stable_native(native: dict) -> tuple[dict, dict]:
    """Keep observed BPTC codec-output variance separate from exact core replay."""
    controlled = dict(native, rows={key: dict(val) for key, val in native["rows"].items()})
    bptc = {}
    for key in ("opaque_desktop_bptc", "alpha_desktop_bptc"):
        row = controlled["rows"][key]
        content = ("container_sha256", "native_payload_sha256", "rgba_decode_sha256", "mip_fidelity")
        bptc[key] = {n: row.pop(n) for n in content}
        row["byte_exact_gate"] = "HOLD_BPTC_codec_output_varied_on_this_pinned_Linux_importer"
        q = bptc[key]["mip_fidelity"][0]
        need(0 < q["rgb_mae_codepoints"] < 5 and q["alpha_mae_codepoints"] < 5,
             "desktop BPTC exceeded detached quality-smoke guard: " + key)
    return controlled, bptc


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--godot", type=lambda x: Path(x).resolve(), required=True)
    p.add_argument("--git-dir", type=lambda x: Path(x).resolve(), required=True)
    p.add_argument("--art-dir", type=lambda x: Path(x).resolve(), required=True,
                   help="read-only exact sanitized generated directory containing manifest.json")
    p.add_argument("--egl", action="store_true", help="optional Linux capability witness; reports actual driver or HOLD")
    p.add_argument("--freeze", type=lambda x: Path(x).resolve(),
                   help="new output directory rather than compare against staged native/reference receipts")
    args = p.parse_args()
    need(sha(args.godot.read_bytes()) == GODOT_SHA, "require pinned official Godot 4.6.3 Linux binary")
    art = art_audit(args.git_dir, args.art_dir)
    with TemporaryDirectory(prefix="orom-lr130-texture-") as d:
        a, ega = cold_run(args.godot, Path(d) / "cold-a", args.egl)
        b, egb = cold_run(args.godot, Path(d) / "cold-b", args.egl)
        a, bptc_a = stable_native(a)
        b, bptc_b = stable_native(b)
        if a != b:
            diff = [key for key in sorted(set(a["rows"]) | set(b["rows"]))
                    if a["rows"].get(key) != b["rows"].get(key)]
            raise ValueError(f"Godot exact-core cold replay mismatch in {diff or 'trace metadata'}")
        need(ega == egb, "surfaceless graphics replay did not repeat exactly on same driver")
    for key in bptc_a:
        sample = bptc_a[key]["mip_fidelity"][0]
        print("BPTC_STRUCTURAL_ONLY", key, sample["rgb_mae_codepoints"],
              "latest_pair_payload_equal", bptc_a[key]["native_payload_sha256"] == bptc_b[key]["native_payload_sha256"])
    trace = encoded(a)
    receipt = encoded({
        "schema": "orom.lr130.texture.receipt/1", "owner_request_commit": OWNER_COMMIT,
        "baseline_art": art, "godot_sha256": GODOT_SHA,
        "native_cold_runs": 2, "native_trace_sha256": sha(trace),
        "cold_exact_core_accept_rows": 13,
        "desktop_bptc_structure_only_rows": 2,
        "accepted_native_rows": sum(not k.startswith("reject_") for k in a["rows"]),
        "rejected_native_rows": sum(k.startswith("reject_") for k in a["rows"]),
        "actual_godot_gpu_renderer": "UNTESTED_headless_dummy",
        "actual_android_a35_device": "UNTESTED",
        "production_art": "zero textures and no changed assets/settings",
        "availability": {"standalone_BasisU_ETC1S_UASTC_toolchain": "unavailable/not required for tested KTX2 payloads",
                         "A35_device_validation": "HOLD until user-authorized device session and actual driver telemetry"},
        "source_sha256": {name: sha((HERE / name).read_bytes())
                          for name in ("fixtures.py", "project.godot", "probe.gd", "run.py")},
    })
    data = {"native.json": trace, "receipt.json": receipt}
    if ega is not None:
        data["software-graphics.json"] = encoded(ega | {"native_trace_sha256": sha(trace),
                                                       "same_driver_cold_runs": 2,
                                                       "wrapper_source_sha256": sha((HERE / "egl_compare.py").read_bytes())})
    if args.freeze:
        args.freeze.mkdir(parents=True, exist_ok=False)
        for name, value in data.items():
            (args.freeze / name).write_bytes(value)
    else:
        for name, value in data.items():
            if name == "software-graphics.json":
                frozen = HERE.parent / "evidence" / name
                # Portability: a new graphics driver yields new evidence, not a fake mismatch.
                if frozen.exists() and json.loads(frozen.read_bytes()).get("graphics_identity") == ega.get("graphics_identity"):
                    need(frozen.read_bytes() == value, f"frozen same-driver {name} mismatch")
                else:
                    print(value.decode(), end="")
            else:
                need((HERE.parent / "evidence" / name).read_bytes() == value, f"frozen {name} mismatch")
    print("TEXTURE_NATIVE_PASS", len(a["rows"]), "rows × 2, trace", sha(trace))
    if ega:
        print("TEXTURE_SURFACELESS", ega["status"])


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, subprocess.SubprocessError, KeyError, struct.error) as e:
        print(f"TEXTURE_HOLD: {e}", file=sys.stderr)
        raise SystemExit(2) from e
