#!/usr/bin/env python3
"""Source-bound2340x1080 Mobile render-scale experiment; plan by default.

Only --run starts the owned authenticated Xorg/native child. The native budget
is600s; the emitted outer argv imposes660s plus a5s kill grace. No import,
editor, export, fixed-FPS, MovieMaker, ordinary-gameplay or A35 claim is made.
"""
from __future__ import annotations

import argparse
import configparser
import ctypes
import ctypes.util
from datetime import datetime, timezone
import hashlib
import json
import math
import os
from pathlib import Path, PurePosixPath
import re
import resource
import secrets
import shutil
import signal
import socket
import stat
import struct
import subprocess
import sys
import time

from PIL import Image

BASE = "a7187e883e5c09ec11dcb76f09a4eff9e35d6e7b"
ENGINE = "f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
BUILD = "7d41c59c457bd5a245092b4e7eb2d833e3b3f8c3"
ICD = "a1b4f20e8d8d435ddda2782e04a89f5961c5dabc26045f99a97f0dab1cbd8646"
LVP = "0004262f4dc95585492d55925face67a79a7c869ad8760b42ae01bd0bdb807a2"
QA = "qa/render_budget_capture.gd"
REPORT = "render-budget-render.json"
PROGRESS = "render-budget-progress.json"
SIZE = (2340, 1080)
NATIVE_SECONDS, OUTER_SECONDS = 600, 660
MAX_FILE = 64 * 1024 * 1024
LABELS = tuple(f"{scene}-{i}-{'automatic' if i in (1, 2) else 'old-ceiling'}"
               for scene in ("coast-day", "village-fog") for i in range(4))
SCOPE = ("Frozen full-main rendering-only ABBA at an actual2340x1080 Window: "
         "explicit0.85 versus2/3 scale,24 warm draws and60 measured intervals. "
         "Changed3D pixel count and renderer LOD responses are disclosed. "
         "Native UI output is unchanged. Software Mobile/Vulkan; no ordinary "
         "AI/audio/persistence CPU, physical A35 FPS/heat or visual acceptance.")
# Independent display configuration: the existing1280x720 wrapper is not used.
XORG_CONFIG = '''Section "ServerFlags"
 Option "AutoAddDevices" "false"
 Option "DontVTSwitch" "true"
EndSection
Section "Device"
 Identifier "Dummy"
 Driver "dummy"
 VideoRam 256000
EndSection
Section "Monitor"
 Identifier "Monitor"
 HorizSync 5.0 - 1000.0
 VertRefresh 5.0 - 200.0
 Modeline "2340x1080" 207.00 2340 2464 2712 3088 1080 1083 1093 1118
EndSection
Section "Screen"
 Identifier "Screen"
 Device "Dummy"
 Monitor "Monitor"
 DefaultDepth 24
 SubSection "Display"
  Depth 24
  Modes "2340x1080"
  Virtual 2340 1080
 EndSubSection
EndSection
'''


class Refusal(ValueError):
    pass


def require(ok, message):
    if not ok:
        raise Refusal(message)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def record(data):
    return {"bytes": len(data), "sha256": digest(data)}


def read(path, maximum=MAX_FILE):
    p = Path(path)
    require(p.is_file() and p.stat().st_size <= maximum, "Missing/oversized input: " + str(p))
    return p.read_bytes()


def sha(path):
    with Path(path).open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def canonical_path(value):
    require(isinstance(value, str) and value and "\\" not in value and "\0" not in value,
            "Invalid relative resource path")
    p = PurePosixPath(value)
    require(not p.is_absolute() and ".." not in p.parts and p.as_posix() == value,
            "Noncanonical/escaping resource path")
    return value


def res_path(value):
    require(isinstance(value, str) and value.startswith("res://"), "Expected res:// dependency")
    return canonical_path(value[6:])


def unique_object(pairs):
    result = {}
    for key, value in pairs:
        require(key not in result, "Duplicate JSON field: " + key)
        result[key] = value
    return result


def json_data(data):
    try:
        return json.loads(data, object_pairs_hook=unique_object,
                          parse_constant=lambda value: (_ for _ in ()).throw(Refusal("Nonfinite JSON")))
    except (ValueError, UnicodeError) as error:
        raise Refusal("Invalid JSON: " + str(error)) from error


def write(path, value):
    p = Path(path)
    temporary = p.with_name(p.name + ".tmp")
    temporary.write_text(json.dumps(value, ensure_ascii=False, indent=2, sort_keys=True,
                                    allow_nan=False) + "\n")
    temporary.replace(p)


def git(root, *args):
    return subprocess.check_output(["git", *args], cwd=root, timeout=15)


def source_snapshot(root, commit, tree, base=BASE):
    require(re.fullmatch("[0-9a-f]{40}", commit or "") and
            re.fullmatch("[0-9a-f]{40}", tree or ""), "Exact source commit/tree required")
    require(git(root, "rev-parse", "HEAD").decode().strip() == commit and
            git(root, "rev-parse", commit + "^{tree}").decode().strip() == tree,
            "Wrong exact project HEAD/tree")
    subprocess.run(["git", "merge-base", "--is-ancestor", base, commit], cwd=root,
                   check=True, timeout=15, stdout=subprocess.DEVNULL)
    rows = {}
    for entry in git(root, "ls-tree", "-r", "-z", commit).split(b"\0"):
        if not entry:
            continue
        metadata, name = entry.split(b"\t", 1)
        mode, kind, oid = metadata.decode().split()
        name = canonical_path(name.decode())
        p = root / name
        require(kind == "blob" and mode in ("100644", "100755") and not p.is_symlink(),
                "Unsupported/symlink tracked source: " + name)
        data = read(p)
        actual_oid = hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()
        require(actual_oid == oid and bool(p.stat().st_mode & stat.S_IXUSR) == (mode == "100755"),
                "Tracked Git bytes/mode changed: " + name)
        rows[name] = {"git_blob": oid, "mode": mode, **record(data)}
    for directory in ("game", "shaders", "qa"):
        for p in (root / directory).rglob("*"):
            if p.is_file() and p.suffix in (".gd", ".tscn", ".tres", ".gdshader", ".gdshaderinc"):
                require(p.relative_to(root).as_posix() in rows, "Untracked runtime/QA input")
    require(QA in rows and "tools/render_budget_probe.py" in rows, "Controller/capture must be committed")
    require(read(root / "tools/render_budget_probe.py") == read(Path(__file__)),
            "Running controller differs from selected source")
    return {"commit": commit, "tree": tree, "files": rows}


class Reader:
    def __init__(self, data):
        self.data, self.at = data, 0

    def take(self, count):
        require(0 <= count <= MAX_FILE and self.at + count <= len(self.data), "Truncated resource table")
        result = self.data[self.at:self.at + count]
        self.at += count
        return result

    def u32(self):
        return struct.unpack("<I", self.take(4))[0]

    def u64(self):
        return struct.unpack("<Q", self.take(8))[0]

    def text(self):
        count = self.u32()
        require(0 < count <= 65536, "Unbounded resource string")
        data = self.take(count)
        require(data[-1:] == b"\0", "Unterminated resource string")
        return data[:-1].decode("utf-8")


def binary_info(data):
    """Bounded4.6 RSRC/RSCC external tables, not a substitute for engine decoding.

    Layout: official4.6.3 core/io/{resource_format_binary,file_access_compressed}.cpp.
    Full original compressed bytes remain independently SHA-bound in the receipt.
    """
    require(len(data) <= MAX_FILE, "Oversized native resource")
    magic = data[:4]
    if magic == b"GST2":
        require(len(data) >= 64, "Truncated texture header")
        version, width, height = struct.unpack_from("<III", data, 4)
        require(version == 1 and 0 < width <= 16384 and 0 < height <= 16384, "Invalid GST2 header")
        return {"magic": "GST2", "width": width, "height": height, "dependencies": []}
    require(magic in (b"RSRC", b"RSCC"), "Invalid native resource header")
    payload = data[4:]
    if magic == b"RSCC":
        require(len(data) >= 16, "Truncated compressed resource")
        codec, block, total = struct.unpack_from("<III", data, 4)
        require(codec == 2 and 0 < block <= 65536 and 0 < total <= MAX_FILE, "Unsupported RSCC bounds/codec")
        count = total // block + 1
        require(count <= 16385 and 16 + 4 * count <= len(data), "Invalid RSCC block table")
        sizes = struct.unpack_from("<" + "I" * count, data, 16)
        library = ctypes.util.find_library("zstd")
        require(library, "libzstd required for full bounded RSCC table validation")
        zstd = ctypes.CDLL(library)
        zstd.ZSTD_decompress.argtypes = [ctypes.c_void_p, ctypes.c_size_t, ctypes.c_void_p, ctypes.c_size_t]
        zstd.ZSTD_decompress.restype = ctypes.c_size_t
        zstd.ZSTD_isError.argtypes, zstd.ZSTD_isError.restype = [ctypes.c_size_t], ctypes.c_uint
        at, parts = 16 + 4 * count, []
        for i, size in enumerate(sizes):
            require(0 < size <= MAX_FILE and at + size <= len(data), "Truncated compressed block")
            expected = block if i < count - 1 else total % block
            output, source = ctypes.create_string_buffer(max(1, expected)), ctypes.create_string_buffer(data[at:at + size])
            actual = zstd.ZSTD_decompress(output, expected, source, size)
            require(not zstd.ZSTD_isError(actual) and actual == expected, "Invalid compressed payload")
            parts.append(output.raw[:actual]); at += size
        require(data[at:] == b"RSCC", "Invalid compressed trailer")
        payload = b"".join(parts)
    r = Reader(payload)
    require([r.u32() for _ in range(5)] == [0, 0, 4, 6, 6], "Wrong native engine/resource version")
    kind, _offset, flags, uid = r.text(), r.u64(), r.u32(), r.u64()
    if flags & 8:
        r.text()
    r.take(44)
    count = r.u32(); require(count <= 65536, "Unbounded native string table")
    for _ in range(count):
        r.text()
    count = r.u32(); require(count <= 4096, "Unbounded native dependency table")
    dependencies = []
    for _ in range(count):
        row = {"type": r.text(), "path": r.text()}
        if flags & 2:
            row["uid"] = r.u64()
        dependencies.append(row)
    count = r.u32(); require(count <= 65536, "Unbounded internal resource table")
    for _ in range(count):
        r.text(); require(r.u64() < len(payload) + (4 if magic == b"RSRC" else 0), "Invalid internal resource offset")
    return {"magic": magic.decode(), "type": kind, "uid": uid, "dependencies": dependencies}


def uid_map(data):
    r, result = Reader(data), {}
    count = r.u32(); require(count <= 50000, "Unbounded UID cache")
    for _ in range(count):
        uid, length = r.u64(), r.u32()
        require(length <= 65536, "Unbounded UID path")
        path = r.take(length).decode()
        require(uid not in result or result[uid] == path, "Conflicting UID cache")
        result[uid] = path
    require(r.at == len(data), "Trailing UID cache data")
    return result


def import_config(data):
    parser = configparser.RawConfigParser(interpolation=None, strict=True)
    # Godot multiline Dictionary values are not INI continuations. We need only
    # single-line binding fields, while hashing every original sidecar byte.
    # Preserve a key for duplicate detection, and consume only known dictionary
    # fields with balanced delimiters. Embedded scene settings can be nested;
    # a regex stopping at the first closing brace is not a ConfigFile parser.
    lines, clean, index = data.decode().splitlines(keepends=True), [], 0
    while index < len(lines):
        line = lines[index]
        match = re.fullmatch(r"(metadata|_subresources|generator_parameters)=\{\s*", line)
        index += 1
        if not match:
            clean.append(line)
            continue
        stack, quoted, escaped = ["{"], False, False
        while stack and index < len(lines):
            line = lines[index]; index += 1
            for at, char in enumerate(line):
                if quoted:
                    if escaped:
                        escaped = False
                    elif char == "\\":
                        escaped = True
                    elif char == '"':
                        quoted = False
                elif char == '"':
                    quoted = True
                elif char in "{[":
                    stack.append(char)
                elif char in "}]":
                    require(stack and stack.pop() == {"}": "{", "]": "["}[char], "Malformed import dictionary")
                    if not stack:
                        require(not line[at + 1:].strip(), "Trailing import dictionary data")
                        break
        require(not stack and not quoted, "Unterminated import dictionary")
        clean.append(match[1] + "={}\n")
    text = "".join(clean)
    try:
        parser.read_string(text)
    except configparser.Error as error:
        raise Refusal("Invalid import sidecar") from error
    return parser


def prepared_snapshot(root, receipt_path, receipt_sha, source):
    receipt_bytes = read(receipt_path)
    require(digest(receipt_bytes) == receipt_sha, "Prepared view receipt hash changed")
    receipt = json_data(receipt_bytes)
    require(receipt.get("destination_commit") == source["commit"] and
            Path(receipt.get("destination", "")).resolve() == root.resolve(), "Prepared receipt is for another source/view")
    donor = Path(receipt.get("source", ""))
    require(donor.is_dir() and donor.resolve() != root.resolve() and
            git(donor, "rev-parse", "HEAD").decode().strip() == receipt.get("source_commit"), "Prepared donor identity changed")
    entries = receipt.get("entries")
    require(isinstance(entries, list) and 0 < len(entries) <= 8192, "Missing/bounded prepared input inventory")
    actual_paths = {p.relative_to(root).as_posix() for p in (root / "assets").rglob("*") if p.is_file()}
    actual_paths |= {p.relative_to(root).as_posix() for p in (root / ".godot/imported").iterdir() if p.is_file()}
    for name in ("uid_cache.bin", "global_script_class_cache.cfg", "extension_list.cfg"):
        if (root / ".godot" / name).is_file():
            actual_paths.add(".godot/" + name)
    names = [canonical_path(row["path"]) for row in entries]
    require(len(names) == len(set(names)) and set(names) == actual_paths, "Incomplete/duplicate/extra prepared input inventory")
    rows, binary, total = {}, {}, 0
    for entry in entries:
        name = entry["path"]
        require(name.startswith(("assets/", ".godot/imported/")) or name in
                (".godot/uid_cache.bin", ".godot/global_script_class_cache.cfg", ".godot/extension_list.cfg"), "Unexpected prepared input path")
        p, original = root / name, donor / name
        data = read(p); total += len(data)
        require(total <= 2 * 1024 ** 3 and record(data) == {k: entry.get(k) for k in ("bytes", "sha256")}, "Prepared bytes differ: " + name)
        require(sha(original) == entry["sha256"], "Prepared donor bytes changed: " + name)
        require(entry.get("mode") in ("preserved_identical", "read_only_consumer_link"), "Unreviewed prepared binding mode")
        if entry["mode"] == "read_only_consumer_link":
            require(p.is_symlink() and p.resolve() == original.resolve(), "Prepared consumer link rebound")
        rows[name] = record(data)
        if p.suffix in (".ctex", ".scn", ".sample", ".oggvorbisstr", ".res"):
            binary[name] = binary_info(data)
    require(".godot/uid_cache.bin" in rows, "Prepared UID cache missing")
    uids = uid_map(read(root / ".godot/uid_cache.bin"))
    available = set(rows) | set(source["files"])
    for name, info in binary.items():
        for dependency in info["dependencies"]:
            target = res_path(dependency["path"])
            require(target in available, "Unbound imported dependency: " + target)
            uid = dependency.get("uid", 0xffffffffffffffff)
            if uid != 0xffffffffffffffff:
                require(uids.get(uid) == "res://" + target, "Unresolved/mismatched imported UID: " + target)
    bindings = {}
    for name in sorted(rows):
        if not name.endswith(".import"):
            continue
        try:
            config = import_config(read(root / name))
        except Refusal as error:
            raise Refusal("Import sidecar " + name + ": " + str(error)) from error
        require(config.has_section("deps") and config.has_section("remap") and config.has_section("params"), "Incomplete import sidecar")
        raw = res_path(json_data(config["deps"]["source_file"]))
        dest = [res_path(value) for value in json_data(config["deps"]["dest_files"])]
        require(raw == name[:-7] and raw in rows and dest and len(dest) == len(set(dest)), "Wrong import raw/destination list")
        mapped = [res_path(json_data(value)) for key, value in config["remap"].items() if key == "path" or key.startswith("path.")]
        require(set(mapped) == set(dest) and all(p in rows and p.startswith(".godot/imported/") for p in dest), "Incomplete imported remap")
        md5_names = {re.sub(r"(?:\.(?:s3tc|etc2))?\.[^.]+$", ".md5", p) for p in dest}
        require(len(md5_names) == 1, "Ambiguous import MD5 receipt")
        md5_name = next(iter(md5_names)); require(md5_name in rows, "Missing import MD5 receipt")
        md5_text = read(root / md5_name).decode()
        # Official4.6.3 FileAccess::get_multiple_md5 concatenates destinations in
        # declared order: core/io/file_access.cpp blobcaae8ee026ca52f3c4a32dea3e34c9111afe0256.
        destination_hash = hashlib.md5()
        for p in dest:
            destination_hash.update(read(root / p))
        require(re.findall(r'^source_md5="([0-9a-f]{32})"$', md5_text, re.M) == [hashlib.md5(read(root / raw)).hexdigest()] and
                re.findall(r'^dest_md5="([0-9a-f]{32})"$', md5_text, re.M) == [destination_hash.hexdigest()], "Stale raw/imported MD5 binding")
        bindings[name] = {"raw": raw, "destinations": dest, "md5": md5_name}
    require(binary and bindings, "No actual prepared native resources")
    return {"receipt_sha256": receipt_sha, "donor_commit": receipt["source_commit"], "files": rows,
            "binary_headers_and_dependencies": binary, "import_bindings": bindings, "total_bytes": total}


def backend_snapshot(godot, icd):
    require(sha(godot) == ENGINE and sha(icd) == ICD, "Official engine/private ICD pin mismatch")
    value = json_data(read(icd))
    library = Path(value["ICD"]["library_path"])
    require(library.is_absolute() and library.is_file() and sha(library) == LVP, "Private Vulkan library pin mismatch")
    return {"engine": {"path": str(godot), "sha256": ENGINE}, "icd": {"path": str(icd), "sha256": ICD},
            "library": {"path": str(library), "sha256": LVP}}


def numeric(value, minimum=0):
    require(type(value) in (int, float) and math.isfinite(value) and value >= minimum, "Invalid/nonfinite numeric observation")
    return value


def integer(value, minimum=0):
    numeric(value, minimum); require(value == int(value), "Nonintegral counter")
    return int(value)


def close(actual, expected):
    return math.isclose(numeric(actual), expected, rel_tol=0, abs_tol=0.000001)


def scale_for(index):
    return 2.0 / 3.0 if index % 4 in (1, 2) else .85


def declared_sources(text):
    match = re.findall(r'^const SOURCES\s*:?=\s*(\[[^\n]+\])', text, re.M)
    require(len(match) == 1, "Capture source inventory is missing/ambiguous")
    names = json_data(match[0]); require(isinstance(names, list) and names and len(names) == len(set(names)), "Invalid source inventory")
    return [canonical_path(name) for name in names]


def validate_photo(photo, index, directory):
    label = LABELS[index]
    name = "render-budget-" + label + ".png"
    require(photo.get("path") == "res://build/" + name and photo.get("size") == list(SIZE), "Missing/wrong original image identity")
    require(close(photo.get("scale"), scale_for(index)), "Image scale mismatch")
    require(close(photo.get("counters", {}).get("scale"), scale_for(index)), "Image renderer counter scale mismatch")
    path = directory / name
    require(path.is_file() and not path.is_symlink() and path.stat().st_size <= 24 * 1024 ** 2 and
            sha(path) == photo.get("sha256"), "Original PNG missing/changed")
    channels = photo.get("image_channels")
    require((photo.get("image_format"), channels) in ((4, 3), (5, 4)), "Missing/wrong image format/channels")
    with Image.open(path) as image:
        require(image.format == "PNG" and image.size == SIZE and image.mode == {3: "RGB", 4: "RGBA"}[channels], "Wrong native PNG dimensions/format")
        image.load()
        require(any(low != high for low, high in image.getextrema()[:3]), "Blank/uniform captured output")
        pixel_hash = digest(image.tobytes())
    observations = photo.get("observations")
    require(isinstance(observations, list) and 24 <= len(observations) <= 60, "Wrong stable-image observation count")
    previous, stable, wall = None, 0, -1
    for draw, row in enumerate(observations, 1):
        checksum = row.get("pixel_sha256")
        require(re.fullmatch("[0-9a-f]{64}", checksum or "") and integer(row.get("draw")) == draw, "Invalid ordered image observation")
        same = previous == checksum
        stable = stable + 1 if same else 0
        require(row.get("same") is same and integer(row.get("stable")) == stable, "Forged stable-image chain")
        current = numeric(row.get("wall_ms"))
        require(wall <= current <= 90000, "Stable-image wall limit/order violated")
        previous, wall = checksum, current
    require(stable >= 12 and previous == pixel_hash, "Saved PNG does not match the final stable original pixels")
    return {"path": name, **record(read(path)), "pixel_sha256": pixel_hash,
            "observed_draws": len(observations), "stable_tail": stable, "settle_wall_ms": wall}


def validate_outputs(report):
    rows = report.get("output_observations")
    expected = [("initial", [2340, 1080]), ("resized-small", [1280, 720]), ("restored", [2340, 1080])]
    require(isinstance(rows, list) and len(rows) == len(expected), "Missing actual image readback stages")
    for row, (label, size) in zip(rows, expected):
        require(row.get("label") == label and row.get("window") == row.get("readback") == size,
                "Actual Window/image readback size mismatch")
        require(integer(row.get("mode")) == 1 and integer(row.get("aspect")) == 4,
                "Actual canvas_items/expand output mode changed")
        logical, stretch, reported = (row.get(key) for key in ("logical_ui", "stretch", "reported_texture"))
        require(all(isinstance(value, list) and len(value) == 2 for value in (logical, stretch, reported)),
                "Missing actual canvas/proxy size observations")
        for axis in range(2):
            require(numeric(logical[axis]) > 0 and numeric(stretch[axis]) > 0 and
                    abs(logical[axis] * stretch[axis] - size[axis]) < .001,
                    "Canvas transform does not map logical UI to Window")
            # Official4.6.3 viewport.cpp blob996d44455b3a9d1257939d6b0da061dc29d5ab05:
            # Window ViewportTexture::get_size re-applies stretch; get_image
            # instead reads the actual renderer texture. Do not use the proxy
            # dimension to prove an actual pixel allocation or resize images.
            require(integer(reported[axis]) == math.ceil(size[axis] * stretch[axis]),
                    "Reported texture dimension disagrees with pinned engine semantics")
    return rows


def validate_report(report, directory, source_hashes):
    require(report.get("schema") == "orom-render-budget-image-cost-v1" and report.get("passed") is True,
            "Missing/refused/incomplete native report")
    checks = report.get("checks")
    require(isinstance(checks, list) and checks and all(row.get("passed") is True for row in checks), "Native check failed")
    names = [row.get("test") for row in checks]
    require(all(isinstance(name, str) for name in names), "Missing native check labels")
    readiness_label = "real content finishes before each frozen view"
    require(names.count(readiness_label) == 2 and
            len([name for name in names if name != readiness_label]) == len(set(names) - {readiness_label}),
            "Duplicate/missing native checks")
    required = {"actual Mobile Vulkan required", "actual output Window and readback are2340x1080",
                "actual main volume handler preserves settled resolution", "actual main explicit quality handler restores valid ceiling",
                "actual surface signal restores720p ceiling", "actual surface signal clamps prior adaptive fraction",
                "audio retires before scene teardown", "all eight ABBA blocks and originals completed", "declared source unchanged"}
    require(required <= set(names), "Required actual main/teardown checks missing")
    require(report.get("source_before") == report.get("source_after") == source_hashes, "Native source inventory differs")
    require(report.get("renderer") == "mobile" and report.get("driver") == "vulkan" and report.get("display") == "X11" and
            "llvmpipe" in str(report.get("adapter", "")).lower(), "Wrong actual renderer/display/adapter")
    require(report.get("window") == report.get("screen") == list(SIZE), "Wrong actual Window/screen size")
    outputs = validate_outputs(report)
    version = report.get("engine", {})
    require(all(version.get(k) == v for k, v in {"major": 4, "minor": 6, "patch": 3, "status": "stable", "build": "official", "hash": BUILD}.items()), "Wrong actual engine build")
    require(0 < numeric(report.get("elapsed_wall_seconds")) <= NATIVE_SECONDS, "Native report wall budget violated")
    blocks, photos = report.get("blocks"), report.get("photos")
    require(isinstance(blocks, list) and len(blocks) == 8 and isinstance(photos, list) and len(photos) == 8, "All eight ABBA blocks/images required")
    loading = report.get("loading")
    require(isinstance(loading, list) and len(loading) == 2, "Both real scene readiness receipts required")
    for row in loading:
        require(1500 <= numeric(row.get("wall_ms")) <= 90000, "Readiness deadline violated")
        stream, content = row.get("stream", {}), row.get("content", {})
        require(stream.get("backdrop_ready") is True and stream.get("worker_active") is False and stream.get("finalizing") is False and
                stream.get("queued_cells") == stream.get("queued_unloads") == 0 and content.get("decor_pending") is False and content.get("sites_building") == [], "Unfinished streaming/builders")
    results, image_rows, previous_end, previous_frame = [], [], -1, -1
    for index, (block, photo) in enumerate(zip(blocks, photos)):
        label, scale = LABELS[index], scale_for(index)
        require(block.get("label") == label and block.get("automatic") is (index % 4 in (1, 2)) and block.get("warm_draws") == 24 and
                block.get("optical_unchanged") is True, "Wrong ABBA order/warmup/optical state")
        state = block.get("sampled_state", {})
        require(state == {"time_scale": 0, "main_process_mode": 4, "main_processing": False,
                          "physics_ticks_per_second": 60, "frame_cap": 30, "inspection": True} and
                state.get("main_processing") is False and state.get("inspection") is True,
                "Capture is not the declared frozen rendering scope")
        optical = block.get("optical", {})
        require(optical == blocks[index - index % 4].get("optical") and optical.get("clock") == (510 if index < 4 else 879) and
                optical.get("viewport") == "(2340, 1080)" and optical.get("fov") == 65 and optical.get("far") == 850,
                "Camera/climate/output changed within a scene")
        budget = block.get("budget", {})
        require(close(budget.get("ceiling"), scale) and close(budget.get("floor"), .6) and budget.get("framebuffer") == list(SIZE) and
                budget.get("quality") == 1 and budget.get("bounded") is block["automatic"], "Wrong declared pixel budget")
        rows = block.get("raw")
        require(isinstance(rows, list) and len(rows) == 60, "Missing/extra measured intervals")
        start, frame = integer(block.get("started_usec")), integer(block.get("first_frame"))
        require(start > previous_end and frame > previous_frame, "Overlapping/out-of-order measured blocks")
        at, intervals = start, []
        for row in rows:
            now, current_frame = integer(row.get("at_usec")), integer(row.get("frame"))
            interval = numeric(row.get("interval_ms"))
            require(now > at and current_frame == frame + 1 and row.get("frame_delta") == 1 and
                    abs(interval - (now - at) / 1000) <= .000001 and close(row.get("scale"), scale), "Raw timing/frame/scale mismatch")
            for counter in ("draw_calls", "primitives", "texture_bytes", "video_bytes", "static_bytes"):
                integer(row.get(counter))
            require(row["draw_calls"] > 0 and row["primitives"] > 0, "Empty measured renderer output")
            for counter in ("render_cpu_ms", "render_gpu_ms"):
                numeric(row.get(counter))
            intervals.append(interval); at, frame = now, current_frame
        require(block.get("ended_usec") == at, "Measured endpoint does not bind raw intervals")
        previous_end, previous_frame = at, frame
        sorted_values = sorted(intervals)
        quantile = lambda q: sorted_values[max(0, math.ceil(q * len(sorted_values)) - 1)]
        results.append({"label": label, "scale": scale, "nominal_3d_pixels": [int(x * scale) for x in SIZE],
                        "pixel_size_is_estimate": True, "samples": 60, "wall_seconds": (at - start) / 1e6,
                        "observed_fps": 60000 / math.fsum(intervals), "p50_ms": quantile(.5), "p95_ms": quantile(.95),
                        "p99_ms": quantile(.99), "mean_ms": math.fsum(intervals) / 60})
        image_rows.append(validate_photo(photo, index, directory))
    require(math.fsum(row["wall_seconds"] for row in results) <= report["elapsed_wall_seconds"], "Measured rows exceed total native duration")
    return {"blocks": results, "images": image_rows, "output_observations": outputs,
            "checks": len(checks), "scope": SCOPE, "visual_review": "pending"}


def validate_log(text):
    require(text.count("OROM_RENDER_BUDGET_RENDER_OK") == 1 and "OROM_RENDER_BUDGET_RENDER_FAILED" not in text,
            "Missing/ambiguous native completion marker")
    require(re.search(r"(?im)(?:^|\s)(?:SCRIPT ERROR:|ERROR:|FATAL:|CRASH:|FAIL )|ObjectDB instances leaked|resources still in use", text) is None,
            "Native error/leak/failure in raw log")
    require("Vulkan" in text and "Mobile" in text and "llvmpipe" in text.lower(), "Raw renderer banner missing")


def stop(process):
    if process is None:
        return {"started": False, "reaped": True}
    try:
        os.killpg(process.pid, signal.SIGTERM)
    except ProcessLookupError:
        pass
    deadline = time.monotonic() + 2
    group_gone = False
    while time.monotonic() < deadline:
        process.poll()
        try:
            os.killpg(process.pid, 0)
        except ProcessLookupError:
            group_gone = True; break
        time.sleep(.02)
    if not group_gone:
        try:
            os.killpg(process.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
    process.wait(timeout=2)
    return {"started": True, "reaped": process.poll() is not None, "returncode": process.returncode,
            "group_termination_requested": True}


def free_display():
    for _ in range(40):
        value = 200 + secrets.randbelow(1800)
        if Path(f"/tmp/.X{value}-lock").exists():
            continue
        with socket.socket() as sock:
            try:
                sock.bind(("127.0.0.1", 6000 + value)); return value
            except OSError:
                continue
    raise Refusal("No free owned display")


def memory_fields(raw, fields):
    """Parse only declared kernel counters, with exact units; never log process arguments."""
    result = {}
    for line in raw.splitlines():
        key, separator, value = line.partition(":")
        if not separator or key not in fields:
            continue
        unit = fields[key]
        match = re.fullmatch(r"\s*([0-9]+)\s*" + (r"kB\s*" if unit == "kib" else ""), value)
        require(match is not None and key not in result, "Invalid or repeated kernel memory field: " + key)
        result[key] = int(match[1])
    return result


def memory_sample(pid, elapsed, proc_root=Path("/proc")):
    row = {"elapsed_seconds": elapsed, "native_pid": pid, "native": {}, "guest": {}, "errors": []}
    for label, path, fields in (
        ("guest", proc_root / "meminfo", {"MemTotal": "kib", "MemAvailable": "kib", "Shmem": "kib"}),
        ("native", proc_root / str(pid) / "status", {"VmRSS": "kib", "VmHWM": "kib", "Threads": "count"}),
    ):
        if label == "native" and pid is None:
            continue
        try:
            row[label] = memory_fields(path.read_text(), fields)
        except (OSError, ValueError) as error:
            row["errors"].append({"scope": label, "reason": type(error).__name__ + ": " + str(error)[:240]})
    return row


def sampled_peak(samples, field):
    values = [row["native"][field] for row in samples if field in row["native"]]
    return max(values) if values else None


def release_owned(child, server, authority):
    """Attempt every owned release before any evidence I/O can fail."""
    result = {}
    for label, process in (("child_cleanup", child), ("display_cleanup", server)):
        try:
            result[label] = stop(process)
        except (OSError, subprocess.SubprocessError) as error:
            result[label] = {"reaped": False, "error": type(error).__name__ + ": " + str(error)}
    try:
        authority.unlink(missing_ok=True)
        result["authority_removed"] = not authority.exists() and not authority.is_symlink()
    except OSError as error:
        result["authority_removed"] = False
        result["authority_cleanup_error"] = type(error).__name__ + ": " + str(error)
    return result


def wait_owned_display(server, number, env, output, deadline):
    """One absolute startup deadline covers TCP and authenticated X11 readiness."""
    started = time.monotonic()
    receipt = {"ready": False, "started_monotonic": started,
               "deadline_monotonic": deadline, "attempts": []}
    try:
        while True:
            require(server.poll() is None, "Owned Xorg exited before readiness")
            remaining = deadline - time.monotonic()
            require(remaining > 0, "Owned authenticated display readiness timeout")
            try:
                with socket.create_connection(("127.0.0.1", 6000 + number), min(.2, remaining)):
                    pass
            except OSError as error:
                receipt["attempts"].append({"phase": "tcp", "error": str(error)})
                time.sleep(min(.05, max(0.0, deadline - time.monotonic())))
                continue
            remaining = deadline - time.monotonic()
            require(remaining > 0, "Owned authenticated display readiness timeout")
            limit = min(1.0, remaining)
            attempt = {"phase": "authenticated_x11", "timeout_seconds": limit,
                       "started_monotonic": time.monotonic()}
            try:
                info = subprocess.run(["xdpyinfo"], env=env, capture_output=True, timeout=limit)
                raw = info.stdout + info.stderr
                attempt.update(returncode=info.returncode, timed_out=False)
            except subprocess.TimeoutExpired as error:
                raw = (error.stdout or b"") + (error.stderr or b"")
                attempt.update(returncode=None, timed_out=True)
            attempt["finished_monotonic"] = time.monotonic()
            name = "display-probe-%03d.log" % (len(receipt["attempts"]) + 1)
            (output / name).write_bytes(raw)
            attempt.update(log=name, **record(raw))
            receipt["attempts"].append(attempt)
            require(server.poll() is None, "Owned Xorg exited before readiness")
            require(time.monotonic() < deadline, "Owned authenticated display readiness timeout")
            if not attempt["timed_out"] and attempt["returncode"] == 0:
                (output / "display-info.log").write_bytes(raw)
                require(re.search(rb"dimensions:\s+2340x1080\s+pixels", info.stdout), "Actual owned display is not2340x1080")
                receipt["ready"] = True
                return
            time.sleep(min(.05, max(0.0, deadline - time.monotonic())))
    except BaseException as error:
        receipt["failure"] = type(error).__name__ + ": " + str(error)
        raise
    finally:
        receipt["finished_monotonic"] = time.monotonic()
        receipt["elapsed_seconds"] = time.monotonic() - started
        write(output / "display-readiness.json", receipt)


def run_native(args, output, backend, deadline):
    binaries = {}
    for binary in ("Xorg", "xauth", "xdpyinfo"):
        require(shutil.which(binary), "Missing display prerequisite: " + binary)
        path = Path(shutil.which(binary)).resolve()
        binaries[binary] = {"path": str(path), "sha256": sha(path)}
    for name in [REPORT, PROGRESS, PROGRESS + ".tmp"] + ["render-budget-" + label + ".png" for label in LABELS]:
        require(not (args.project / "build" / name).exists(), "Refuse stale native artifact: " + name)
    number = free_display(); authority = output / "authority"; authority.touch(mode=0o600)
    config = output / "xorg.conf"; config.write_text(XORG_CONFIG)
    env = os.environ.copy()
    env.update(DISPLAY=f"127.0.0.1:{number}", XAUTHORITY=str(authority), VK_ICD_FILENAMES=str(args.icd),
               LD_LIBRARY_PATH=str(Path(backend["library"]["path"]).parent), LIBGL_ALWAYS_SOFTWARE="1")
    for key, name in (("XDG_CACHE_HOME", "cache"), ("XDG_DATA_HOME", "user-data"), ("XDG_CONFIG_HOME", "user-config")):
        p = output / name; p.mkdir(); env[key] = str(p)
    command = [str(args.godot), "--path", str(args.project), "--rendering-method", "mobile", "--rendering-driver", "vulkan",
               "--audio-driver", "Dummy", "--resolution", "2340x1080", "--position", "0,0", "--script", "res://" + QA]
    server = child = None
    start = None
    memory = [memory_sample(None, 0.0)]
    proof = {"command": command, "config_sha256": digest(XORG_CONFIG.encode()), "display": env["DISPLAY"],
             "display_binaries": binaries, "native_started": False,
             "native_timeout_seconds": NATIVE_SECONDS, "outer_timeout_seconds": OUTER_SECONDS,
             "memory_scope": "Owned native PID RSS/HWM/threads and guest MemAvailable/Shmem every100ms; no host-wide attribution or kernel OOM cause. Parent RUSAGE_CHILDREN includes display/preflight children.",
             "parent_children_peak_rss_kib_before": resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss,
             "cache_policy": "Fresh XDG directories; one sequential ABBA process, no cache seed or save/settings copied",
             "display_authentication": "Temporary MIT-MAGIC-COOKIE-1; cookie never persisted in evidence"}
    write(output / "launch.json", proof)
    try:
        subprocess.run(["xauth", "-f", str(authority), "add", env["DISPLAY"], "MIT-MAGIC-COOKIE-1", secrets.token_hex(16)],
                       check=True, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, timeout=5)
        with (output / "xorg-server.log").open("wb") as log:
            server = subprocess.Popen(["Xorg", ":" + str(number), "-noreset", "-nolisten", "unix", "-nolisten", "local",
                                       "-listen", "tcp", "-auth", str(authority), "-config", str(config), "-logfile", str(output / "xorg.log")],
                                      stdout=log, stderr=subprocess.STDOUT, start_new_session=True)
        ready = time.monotonic() + 15
        wait_owned_display(server, number, env, output, ready)
        require(deadline - time.monotonic() >= NATIVE_SECONDS + 5, "Insufficient outer budget before native launch")
        start = time.monotonic(); proof["started_utc"] = datetime.now(timezone.utc).isoformat()
        with (output / "engine.log").open("wb") as log:
            child = subprocess.Popen(command, cwd=args.project, env=env, stdin=subprocess.DEVNULL,
                                     stdout=log, stderr=subprocess.STDOUT, start_new_session=True)
            proof.update(native_started=True, pid=child.pid)
            write(output / "launch.json", proof)
            while child.poll() is None:
                require(server.poll() is None, "Owned display exited while rendering")
                require(time.monotonic() - start < NATIVE_SECONDS and time.monotonic() < deadline, "Native/outer wall deadline exceeded")
                memory.append(memory_sample(child.pid, time.monotonic() - start))
                time.sleep(.1)
        proof.update(returncode=child.returncode, wall_seconds=time.monotonic() - start,
                     finished_utc=datetime.now(timezone.utc).isoformat())
        require(child.returncode == 0, "Native child refused/failed/interrupted: " + str(child.returncode))
    finally:
        proof.update(release_owned(child, server, authority))
        if child is not None and start is not None:
            proof.setdefault("returncode", child.returncode)
            proof.setdefault("wall_seconds", time.monotonic() - start)
            proof.setdefault("finished_utc", datetime.now(timezone.utc).isoformat())
        memory.append(memory_sample(None, time.monotonic() - start if start is not None else 0.0))
        proof["parent_children_peak_rss_kib_after"] = resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss
        proof["sampled_native_peak_rss_kib"] = sampled_peak(memory, "VmRSS")
        proof["sampled_native_peak_hwm_kib"] = sampled_peak(memory, "VmHWM")
        write(output / "memory-samples.json", {"scope": proof["memory_scope"], "samples": memory})
        if start is not None:
            proof["native_plus_display_cleanup_seconds"] = time.monotonic() - start
        proof["display_binaries_unchanged"] = all(sha(row["path"]) == row["sha256"] for row in binaries.values())
        proof["config_unchanged"] = sha(config) == proof["config_sha256"]
        write(output / "launch.json", proof)
        native = output / "native"; native.mkdir(exist_ok=True)
        for name in [REPORT, PROGRESS, PROGRESS + ".tmp"] + ["render-budget-" + label + ".png" for label in LABELS]:
            p = args.project / "build" / name
            if p.is_file():
                require(not p.is_symlink(), "Unexpected linked native output")
                shutil.copyfile(p, native / name)
    require(proof["child_cleanup"]["reaped"] and proof["display_cleanup"]["reaped"] and proof["authority_removed"], "Owned process/display/auth cleanup failed")
    require(proof["config_unchanged"] and proof["display_binaries_unchanged"], "Owned display inputs changed")
    return proof


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    for name in ("project", "godot", "icd", "prepared-receipt", "output"):
        parser.add_argument("--" + name, type=Path, required=True)
    for name in ("source-commit", "source-tree", "prepared-sha256"):
        parser.add_argument("--" + name, required=True)
    parser.add_argument("--run", action="store_true")
    args = parser.parse_args(argv)
    for name in ("project", "godot", "icd", "prepared_receipt", "output"):
        setattr(args, name, getattr(args, name).absolute())
    require(not args.output.exists() and not args.output.is_relative_to(args.project), "Fresh external output required")
    args.output.mkdir(parents=True, mode=0o700)
    start = time.monotonic(); deadline = start + OUTER_SECONDS
    proof = {"schema": "orom-render-budget-probe-v1", "passed": False, "engine_launched": False,
             "source_commit": args.source_commit, "source_tree": args.source_tree, "started_utc": datetime.now(timezone.utc).isoformat(),
             "workflow_run_id": None, "scope": SCOPE, "host_wide_isolation_verified": False}
    before = prepared = backend = None
    old_term = signal.signal(signal.SIGTERM, lambda *_: (_ for _ in ()).throw(Refusal("Outer invocation interrupted")))
    try:
        before = source_snapshot(args.project, args.source_commit, args.source_tree)
        prepared = prepared_snapshot(args.project, args.prepared_receipt, args.prepared_sha256, before)
        backend = backend_snapshot(args.godot, args.icd)
        write(args.output / "source-before.json", before); write(args.output / "prepared-before.json", prepared)
        proof["backend_before"] = backend
        source_hashes = {name: before["files"][name]["sha256"] for name in declared_sources(read(args.project / QA).decode())}
        plan_args = [value for value in (argv if argv is not None else sys.argv[1:]) if value != "--run"]
        for index, value in enumerate(plan_args):
            if value == "--output":
                plan_args[index + 1] = "<fresh-execution-output>"
            elif value.startswith("--output="):
                plan_args[index] = "--output=<fresh-execution-output>"
        proof["plan"] = {"native_seconds": NATIVE_SECONDS, "outer_seconds": OUTER_SECONDS, "kill_grace_seconds": 5,
                         "xorg_config": XORG_CONFIG, "xorg_config_sha256": digest(XORG_CONFIG.encode()),
                         "capture": QA, "declared_source_hashes": source_hashes,
                         "outer_argv_template": ["timeout", "--signal=TERM", "--kill-after=5", "660", sys.executable, str(Path(__file__).resolve()), *plan_args, "--run"],
                         "fresh_output_required_on_run": True}
        if args.run:
            proof["launch_requested"] = True
            proof["launch"] = run_native(args, args.output, backend, deadline)
            log_bytes = read(args.output / "engine.log")
            validate_log(log_bytes.decode(errors="replace")); proof["validated_log"] = record(log_bytes)
            report_bytes = read(args.output / "native" / REPORT)
            report = json_data(report_bytes); proof["validated_report"] = record(report_bytes)
            proof["result"] = validate_report(report, args.output / "native", source_hashes)
            require(report["elapsed_wall_seconds"] <= proof["launch"]["wall_seconds"] + 1, "Native report duration exceeds actual child")
            proof["passed"] = True
        else:
            proof["status"] = "prepared_only_not_executed"
    except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError) as error:
        proof["failure"] = type(error).__name__ + ": " + str(error)[:2000]
    finally:
        signal.signal(signal.SIGTERM, signal.SIG_IGN)
        try:
            launch_path = args.output / "launch.json"
            if launch_path.is_file():
                proof["launch"] = json_data(read(launch_path))
            proof["engine_launched"] = proof.get("launch", {}).get("native_started") is True
            if before is not None:
                after = source_snapshot(args.project, args.source_commit, args.source_tree)
                write(args.output / "source-after.json", after); require(before == after, "Source mutated during invocation")
                proof["source_unchanged"] = True
            if prepared is not None:
                after = prepared_snapshot(args.project, args.prepared_receipt, args.prepared_sha256, before)
                write(args.output / "prepared-after.json", after); require(prepared == after, "Prepared inputs/donor mutated")
                proof["prepared_unchanged"] = True
            if backend is not None:
                proof["backend_after"] = backend_snapshot(args.godot, args.icd)
                require(backend == proof["backend_after"], "Engine/backend mutated")
            for field, path in (("validated_log", args.output / "engine.log"),
                                ("validated_report", args.output / "native" / REPORT)):
                if field in proof:
                    require(record(read(path)) == proof[field], "Validated native report/log changed during final proof")
            for row in proof.get("result", {}).get("images", []):
                require(record(read(args.output / "native" / row["path"])) == {k: row[k] for k in ("bytes", "sha256")},
                        "Validated original PNG changed during final proof")
        except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError) as error:
            proof["passed"] = False; proof["integrity_failure"] = type(error).__name__ + ": " + str(error)[:2000]
        proof.update(finished_utc=datetime.now(timezone.utc).isoformat(), wall_seconds=time.monotonic() - start)
        if proof["wall_seconds"] > OUTER_SECONDS:
            proof["passed"] = False; proof["outer_deadline_exceeded"] = True
        proof["outputs"] = {p.relative_to(args.output).as_posix(): {"bytes": p.stat().st_size, "sha256": sha(p)}
                            for p in sorted(args.output.rglob("*")) if p.is_file() and
                            not any(part in ("cache", "user-data", "user-config") for part in p.relative_to(args.output).parts)}
        write(args.output / "proof.json", proof); signal.signal(signal.SIGTERM, old_term)
    accepted = proof["passed"] or (not args.run and "failure" not in proof and "integrity_failure" not in proof)
    print(("OROM_RENDER_BUDGET_PROBE_OK" if proof["passed"] else "OROM_RENDER_BUDGET_PLAN_OK" if accepted else "OROM_RENDER_BUDGET_PROBE_FAILED") + " " + str(args.output))
    return 0 if accepted else 1


if __name__ == "__main__":
    raise SystemExit(main())
