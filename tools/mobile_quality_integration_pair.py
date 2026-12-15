#!/usr/bin/env python3
"""Pinned source16/integration quality-cost observation; never a capsule ablation.

Public interfaces reused, unchanged, from controller71914: backend_proof,
load_cache_seed, prepare_cache_pair, cache_inventory, record_cache_final,
check_seed_unchanged, memory, load_observer and validate_pair. The native observer
and its validator remain the exact6fa9 published bytes. No monkeypatching.
"""
from __future__ import annotations

import argparse
import ctypes
import ctypes.util
import functools
import hashlib
import importlib.util
import json
import os
from pathlib import Path, PurePosixPath
import re
import stat
import struct
import subprocess
import sys
import time

SOURCE16 = "1cefb799ad4b6519b02ead0aded31d546c5cdf31"
INTEGRATED = "1a4f06f39e851dfb640b876a29a2769231714b5b"
TREES = {SOURCE16: "f8faa0893de3858cf0817f9612856d8917aff082",
         INTEGRATED: "1f5440ddfa7d008c58c8fed3cfbd0281b85d10ef"}
PAIR_COMMIT = "71914eb33c89b3ce159691b6c66957f132bda784"
PAIR_SHA256 = "ff9ab2e9202ad06cd8c9dcc93f357d51048bbf5702db77ca058e8c1bef9a72ff"
OBSERVER = "6fa9d81104d49b51a40d0ff0fb73b8f3399a9980"
MANIFEST_PATH = "qa/fixtures/mobile_quality_integration_1a4f.json"
MANIFEST_SHA256 = "553163f7636144bd59e8875bc0fac5cb6f02aaa591df1298fa569027c7afcd19"
SOURCE_SCOPE = ("game", "shaders", "assets", "project.godot", "export_presets.cfg")
CONTEXT_FILES = (".godot/uid_cache.bin", ".godot/global_script_class_cache.cfg",
                 ".godot/extension_list.cfg")
MAX_INPUT_BYTES = 32 * 1024 * 1024
SCOPE = ("Whole integrated quality-cost comparison against source16. Changed hand, "
         "cabin, fauna, terrain, sky and lifecycle work is explicit. This is not a "
         "capsule-only/Terrain-only causal comparison. Same6fa9 observer, authored "
         "initial weather/route, normal callbacks for motion,60Hz target,time_scale1, "
         "24warm draws,at least60real intervals and20wall seconds for motion; "
         "90s readiness/120s sample/360s process/600s native queue. External owned "
         "display must impose660s total. Software Vulkan is not A35 evidence.")


class Refusal(ValueError):
    pass


def require(ok, message):
    if not ok:
        raise Refusal(message)


def sha_bytes(data):
    return hashlib.sha256(data).hexdigest()


def canonical(value):
    return json.dumps(value, sort_keys=True, separators=(",", ":"), ensure_ascii=False).encode()


def path_name(name):
    require(isinstance(name, str) and name and "\\" not in name and "\0" not in name,
            "Invalid manifest path")
    p = PurePosixPath(name)
    require(not p.is_absolute() and ".." not in p.parts and p.as_posix() == name,
            "Noncanonical manifest path")
    return name


def read(path):
    path = Path(path)
    require(path.is_file() and path.stat().st_size <= MAX_INPUT_BYTES,
            "Missing/oversized input: " + str(path))
    return path.read_bytes()


def record(data):
    return {"bytes": len(data), "sha256": sha_bytes(data)}


def git(root, *args):
    return subprocess.check_output(["git", *args], cwd=root)


def write(path, value):
    Path(path).write_text(json.dumps(value, indent=2, sort_keys=True) + "\n")


def load_public_pair():
    path = Path(__file__).with_name("mobile_quality_profile_pair.py")
    require(sha_bytes(read(path)) == PAIR_SHA256, "Changed published71914 cache/condition library")
    spec = importlib.util.spec_from_file_location("orom_lr022_published_pair71914", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    require(module.OBSERVER == OBSERVER and module.SOURCE16 == SOURCE16,
            "Wrong published observer/library identities")
    return module


pair = load_public_pair()


def parsed_sections(data):
    out, section = {}, ""
    for line in data.decode("utf-8").splitlines():
        if line.startswith("[") and line.endswith("]"):
            section = line[1:-1]
            require(section not in out, "Duplicate import section")
            out[section] = []
        elif section:
            out[section].append(line)
    return {key: "\n".join(value).strip() for key, value in out.items()}


def string_value(section, key):
    matches = re.findall(r"^" + re.escape(key) + r'=("(?:[^"\\]|\\.)*")$', section, re.M)
    require(len(matches) == 1, "Missing/ambiguous import field: " + key)
    return json.loads(matches[0])


def resource_path(text):
    require(isinstance(text, str) and text.startswith("res://"), "Expected res:// resource")
    return path_name(text[6:])


def uid_int(text):
    require(re.fullmatch(r"uid://[a-y0-8]+", text) is not None, "Invalid Godot UID")
    number = 0
    for char in text[6:]:
        number = number * 34 + (ord(char)-97 if "a" <= char <= "y" else ord(char)-48+25)
    return number & 0x7fffffffffffffff


class Reader:
    def __init__(self, data):
        self.data, self.at = data, 0

    def take(self, count):
        require(0 <= count <= MAX_INPUT_BYTES and self.at + count <= len(self.data),
                "Truncated/oversized binary resource table")
        value = self.data[self.at:self.at+count]
        self.at += count
        return value

    def u32(self):
        return struct.unpack("<I", self.take(4))[0]

    def u64(self):
        return struct.unpack("<Q", self.take(8))[0]

    def text(self):
        count = self.u32()
        require(0 < count <= 65536, "Unbounded resource string")
        value = self.take(count)
        require(value[-1:] == b"\0", "Resource string lacks terminator")
        return value[:-1].decode("utf-8")


@functools.lru_cache(maxsize=1)
def zstd_library():
    name = ctypes.util.find_library("zstd")
    require(name is not None, "libzstd is required to validate RSCC; no unverified fallback")
    lib = ctypes.CDLL(name)
    lib.ZSTD_decompress.argtypes = [ctypes.c_void_p, ctypes.c_size_t, ctypes.c_void_p, ctypes.c_size_t]
    lib.ZSTD_decompress.restype = ctypes.c_size_t
    lib.ZSTD_isError.argtypes = [ctypes.c_size_t]
    lib.ZSTD_isError.restype = ctypes.c_uint
    return lib


def zstd_block(data, expected):
    """Bounded Godot RSCC codec2 decode using the platform's real libzstd."""
    lib = zstd_library()
    output = ctypes.create_string_buffer(max(1, expected))
    source = ctypes.create_string_buffer(data)
    size = lib.ZSTD_decompress(output, expected, source, len(data))
    require(not lib.ZSTD_isError(size) and size == expected, "Invalid compressed resource block")
    return output.raw[:size]


def binary_info(data):
    """Read pinned4.6 binary headers plus complete external dependency tables.

    Source: Godot4.6.3-stable core/io/{file_access_compressed,
    resource_format_binary,resource_uid}.cpp. Full payload hashes are also pinned.
    """
    require(len(data) <= MAX_INPUT_BYTES, "Oversized imported payload")
    magic = data[:4]
    if magic == b"GST2":
        require(len(data) >= 40, "Truncated GST2")
        version, width, height = struct.unpack_from("<III", data, 4)
        require(version == 1 and 0 < width <= 8192 and 0 < height <= 8192, "Invalid GST2 dimensions/version")
        return {"magic": "GST2", "format": version, "width": width, "height": height,
                "external_resources": []}
    require(magic in (b"RSRC", b"RSCC"), "Invalid imported resource magic")
    if magic == b"RSCC":
        require(len(data) >= 16, "Truncated RSCC")
        mode, block, total = struct.unpack_from("<III", data, 4)
        require(mode == 2 and 0 < block <= 65536 and 0 < total <= MAX_INPUT_BYTES,
                "Unsupported RSCC codec/bounds")
        count = total // block + 1
        require(count <= 8193 and len(data) >= 16 + count * 4, "Invalid compressed block table")
        sizes = struct.unpack_from("<" + "I" * count, data, 16)
        at, chunks = 16 + count * 4, []
        for index, size in enumerate(sizes):
            require(0 < size <= MAX_INPUT_BYTES and at + size <= len(data), "Truncated compressed input")
            expected = block if index < count - 1 else total % block
            chunks.append(zstd_block(data[at:at+size], expected))
            at += size
        require(data[at:] == b"RSCC", "Unexpected compressed resource trailer")
        payload = b"".join(chunks)
        require(len(payload) == total, "Wrong decoded resource length")
    else:
        payload = data[4:]
    r = Reader(payload)
    endian, real64, major, minor, version = [r.u32() for _ in range(5)]
    require((endian, real64, major, minor, version) == (0, 0, 4, 6, 6), "Wrong native resource format/engine")
    kind, import_offset, flags, own_uid = r.text(), r.u64(), r.u32(), r.u64()
    if flags & 8:
        r.text()
    r.take(44)
    strings = r.u32()
    require(strings <= 65536, "Unbounded native string table")
    for _ in range(strings):
        r.text()
    count = r.u32()
    require(count <= 256, "Unbounded external resource table")
    dependencies = []
    for _ in range(count):
        item = {"type": r.text(), "path": r.text()}
        if flags & 2:
            item["uid"] = r.u64()
        dependencies.append(item)
    internals = r.u32()
    require(internals <= 65536, "Unbounded internal resource table")
    for _ in range(internals):
        r.text()
        require(r.u64() < len(payload) + (4 if magic == b"RSRC" else 0), "Internal resource offset out of range")
    return {"magic": magic.decode(), "type": kind, "engine": [major, minor], "format": version,
            "flags": flags, "self_uid": own_uid, "import_metadata_offset": import_offset,
            "string_count": strings, "internal_resources": internals,
            "external_resources": dependencies, "decoded_bytes": len(payload)}


def uid_map(data):
    r, mapping = Reader(data), {}
    count = r.u32()
    require(count <= 50000, "Unbounded UID cache")
    for _ in range(count):
        key, length = r.u64(), r.u32()
        require(length <= 65536, "Unbounded UID path")
        value = r.take(length).decode("utf-8")
        require(key not in mapping or mapping[key] == value, "Conflicting UID mapping")
        mapping[key] = value
    require(r.at == len(data), "Trailing UID cache data")
    return mapping


def binding_record(project, name):
    """Read one exact raw/.import/.md5/payload bundle; never import or mutate."""
    raw = read(project / name)
    sidecar = name + ".import"
    side_bytes = read(project / sidecar)
    sections = parsed_sections(side_bytes)
    mapped = resource_path(string_value(sections["remap"], "path"))
    require(mapped.startswith(".godot/imported/"), "Imported payload outside cache")
    require(resource_path(string_value(sections["deps"], "source_file")) == name, "Wrong raw import source")
    destinations = re.findall(r"^dest_files=(\[.*\])$", sections["deps"], re.M)
    require(len(destinations) == 1 and json.loads(destinations[0]) == ["res://" + mapped], "Wrong/multiple import destinations")
    importer, kind = string_value(sections["remap"], "importer"), string_value(sections["remap"], "type")
    expected = {".glb": ("scene", "PackedScene", ".scn"), ".svg": ("texture", "CompressedTexture2D", ".ctex"),
                ".wav": ("wav", "AudioStreamWAV", ".sample")}.get(Path(name).suffix)
    require(expected is not None and (importer, kind, Path(mapped).suffix) == expected, "Wrong raw/importer/type")
    uid = string_value(sections["remap"], "uid")
    md5_path = str(PurePosixPath(mapped).with_suffix(".md5"))
    md5_data, payload = read(project / md5_path), read(project / mapped)
    source_md5 = re.findall(r'^source_md5="([0-9a-f]{32})"$', md5_data.decode(), re.M)
    dest_md5 = re.findall(r'^dest_md5="([0-9a-f]{32})"$', md5_data.decode(), re.M)
    require(source_md5 == [hashlib.md5(raw).hexdigest()] and dest_md5 == [hashlib.md5(payload).hexdigest()],
            "Import receipt does not bind actual raw/cache bytes")
    info = binary_info(payload)
    require(info["external_resources"] == [], "External resource dependencies need a new explicit reviewed manifest")
    if Path(name).suffix == ".svg":
        require((info["width"], info["height"]) == (512, 256), "Wrong dial texture dimensions")
    else:
        require(info["type"] == kind, "Native header type mismatch")
    return {"raw": {"path": name, **record(raw)}, "sidecar": {"path": sidecar, **record(side_bytes)},
            "payload": {"path": mapped, **record(payload)}, "md5": {"path": md5_path, **record(md5_data)},
            "params_sha256": sha_bytes(sections["params"].encode()), "uid": uid, "uid_integer": uid_int(uid),
            "importer": importer, "type": kind, "source_md5": source_md5[0], "dest_md5": dest_md5[0], "binary": info}


def git_tree(root, commit):
    rows = {}
    for entry in git(root, "ls-tree", "-r", "-z", commit).split(b"\0"):
        if not entry:
            continue
        meta, name = entry.split(b"\t", 1)
        mode, kind, oid = meta.decode().split()
        name = path_name(name.decode())
        require(kind == "blob" and mode in ("100644", "100755"), "Unsupported tracked Git entry")
        rows[name] = {"mode": mode, "oid": oid}
    return rows


def verify_source(root, commit):
    require(commit in TREES and git(root, "rev-parse", "HEAD").decode().strip() == commit,
            "Wrong exact gameplay checkout")
    require(git(root, "rev-parse", commit + "^{tree}").decode().strip() == TREES[commit], "Wrong exact gameplay tree")
    wanted, actual = git_tree(root, commit), {}
    for name, row in wanted.items():
        path = root / name
        require(not path.is_symlink(), "Tracked source must be an independent checked-out file: " + name)
        data = read(path)
        oid = hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()
        require(oid == row["oid"], "Tracked bytes differ from pinned Git: " + name)
        require(bool(path.stat().st_mode & stat.S_IXUSR) == (row["mode"] == "100755"), "Tracked mode differs: " + name)
        actual[name] = sha_bytes(data)
    for prefix in ("game", "shaders"):
        for path in (root / prefix).rglob("*"):
            if path.is_file() and path.suffix in (".gd", ".tscn", ".tres", ".gdshader", ".gdshaderinc"):
                require(path.relative_to(root).as_posix() in wanted, "Untracked runtime source in measured project")
    observer = {}
    for name in pair.OBSERVER_FILES:
        pinned = git(root, "show", OBSERVER + ":" + name)
        require(read(root / name) == pinned, "Changed published6fa9 observer: " + name)
        observer[name] = sha_bytes(pinned)
    return {"source_commit": commit, "source_tree": TREES[commit], "source": actual,
            "observer_commit": OBSERVER, "observer_hashes": observer}


def validate_manifest(manifest):
    require(manifest.get("schema") == "orom-lr022-integrated-inputs-v1", "Wrong integration manifest schema")
    require(manifest.get("source16") == {"commit": SOURCE16, "tree": TREES[SOURCE16]} and
            manifest.get("integrated") == {"commit": INTEGRATED, "tree": TREES[INTEGRATED]}, "Unapproved source/tree")
    changes = manifest.get("changes")
    require(isinstance(changes, list) and len(changes) == 49, "Missing explicit49-path integration scope")
    paths = [path_name(row["path"]) for row in changes]
    require(paths == sorted(set(paths)), "Duplicate/unordered changed path")
    require(all(p == "project.godot" or p == "export_presets.cfg" or p.split("/")[0] in SOURCE_SCOPE[:3]
                for p in paths), "Scope includes an unapproved input family")
    resources = manifest.get("resources")
    require(isinstance(resources, list) and len(resources) == 13, "Missing exact13 changed raw resource bindings")
    resource_paths = [path_name(row["path"]) for row in resources]
    require(resource_paths == sorted(set(resource_paths)) and all(p in paths for p in resource_paths),
            "Invalid changed raw resource set")
    require(resource_paths == [p for p in paths if p.startswith("assets/") and
                              Path(p).suffix in (".glb", ".svg", ".wav")],
            "Not every changed native raw asset is explicitly bound")
    for row in resources:
        for role in ("source16", "integrated"):
            binding = row[role]
            if binding is None:
                require(role == "source16", "Integrated binding may not be absent")
                continue
            require(binding["raw"]["path"] == row["path"], "Wrong resource binding name")
            for key in ("raw", "sidecar", "payload", "md5"):
                item = binding[key]
                path_name(item["path"])
                require(type(item["bytes"]) is int and 0 < item["bytes"] <= MAX_INPUT_BYTES and
                        re.fullmatch(r"[0-9a-f]{64}", item["sha256"]) is not None, "Invalid resource digest/size")
            require(binding["binary"]["external_resources"] == [], "Unreviewed external dependency")
    require(set(manifest.get("context", {})) == {"source16", "integrated"}, "Missing per-source UID/context proof")
    for context in manifest["context"].values():
        require(set(context) == set(CONTEXT_FILES), "Missing native import metadata path")
        require(context[CONTEXT_FILES[0]] is not None and context[CONTEXT_FILES[1]] is not None,
                "UID/class metadata may not be omitted")
    require(set(manifest.get("common_inputs", {})) == {"assets_and_import_sidecars", "imported_cache"},
            "Missing common prepared-input digest")
    require(set(manifest.get("direct_path_loaders", {})) == {"source16", "integrated"},
            "Missing per-source resource loading proof")
    for role in ("source16", "integrated"):
        refs = manifest["direct_path_loaders"][role]
        require(isinstance(refs, list) and sorted(ref["asset"] for ref in refs) ==
                [row["path"] for row in resources if row[role] is not None],
                "Every changed resource needs exactly one reviewed direct-path loader")
        for ref in refs:
            path_name(ref["source"])
            require(ref["tokens"] and all(isinstance(token, str) and token for token in ref["tokens"]),
                    "Empty direct-path loader proof")
    return manifest


def verify_manifest_git(root, manifest):
    before, after = git_tree(root, SOURCE16), git_tree(root, INTEGRATED)
    actual_paths = git(root, "diff", "--name-only", "--no-renames", SOURCE16, INTEGRATED, "--", *SOURCE_SCOPE).decode().splitlines()
    require(actual_paths == [row["path"] for row in manifest["changes"]], "Actual integration49-path diff changed")
    for row in manifest["changes"]:
        name = row["path"]
        for role, tree, commit in (("source16", before, SOURCE16), ("integrated", after, INTEGRATED)):
            wanted = None if name not in tree else {**tree[name], **record(git(root, "show", commit + ":" + name))}
            require(row[role] == wanted, "Manifest does not bind exact Git change: " + name)


def excluded_inputs(manifest):
    assets = {row["path"] for row in manifest["changes"] if row["path"].startswith("assets/")}
    imported = set()
    for row in manifest["resources"]:
        for role in ("source16", "integrated"):
            if row[role] is not None:
                assets.add(row[role]["sidecar"]["path"])
                imported.update(row[role][key]["path"] for key in ("payload", "md5"))
    return {"assets_and_import_sidecars": assets, "imported_cache": imported}


def fingerprint_map(values):
    return {"files": len(values), "sha256": sha_bytes(canonical(values))}


def verify_inputs(root, role, manifest, helper):
    commit = SOURCE16 if role == "source16" else INTEGRATED
    identity = verify_source(root, commit)
    inventory = helper.inventory(root)
    require(inventory["source"] == identity["source"], "Independent source inventories disagree")
    context = {name: record(read(root / name)) if (root / name).exists() else None for name in CONTEXT_FILES}
    require(context == manifest["context"][role], "Native UID/class/extension context differs from reviewed input")
    uids = uid_map(read(root / CONTEXT_FILES[0]))
    bindings = []
    for row in manifest["resources"]:
        expected = row[role]
        if expected is None:
            for key in ("raw", "sidecar", "payload", "md5"):
                require(not (root / row["integrated"][key]["path"]).exists(), "New integrated resource leaked into baseline")
            continue
        actual = binding_record(root, row["path"])
        require(actual == expected, "Raw/import/settings/payload binding changed: " + row["path"])
        require(uids.get(actual["uid_integer"]) in (None, "res://" + row["path"]), "UID collision with another resource")
        if "self_uid" in actual["binary"]:
            require(actual["binary"]["self_uid"] in (0xffffffffffffffff, actual["uid_integer"]), "Binary and remap UID disagree")
        bindings.append({"path": row["path"], "binding": actual, "uid_mapping": uids.get(actual["uid_integer"])})
    exclusions, common = excluded_inputs(manifest), {}
    for family in exclusions:
        common[family] = {p: h for p, h in inventory[family].items() if p not in exclusions[family]}
        require(fingerprint_map(common[family]) == manifest["common_inputs"][family],
                "Common prepared inputs differ from the reviewed baseline: " + family)
    for ref in manifest["direct_path_loaders"][role]:
        code = read(root / path_name(ref["source"]))
        require(sha_bytes(code) == ref["source_sha256"] and all(token in code.decode() for token in ref["tokens"]),
                "Changed direct-path resource loader")
    all_code = "\n".join(read(root / name).decode() for name in identity["source"]
                         if name.startswith("game/") and name.endswith((".gd", ".tscn", ".tres")))
    for binding in bindings:
        uid = binding["binding"]["uid"]
        require(uid not in all_code or binding["uid_mapping"] == "res://" + binding["path"],
                "Runtime UID reference is unresolved")
    return {"identity": identity, "inventory": inventory, "context": context, "bindings": bindings,
            "common_inputs": common, "direct_path_loaders": manifest["direct_path_loaders"][role]}


def compare_inputs(first, second):
    for family in ("assets_and_import_sidecars", "imported_cache"):
        require(first["common_inputs"][family] == second["common_inputs"][family], "Common input equality failed: " + family)
    require(first["identity"]["observer_hashes"] == second["identity"]["observer_hashes"], "Observers differ")


def finish_integrity(receipt, before, after, engine_before, engine_after, backend_before, backend_after):
    receipt["inputs_unchanged"] = before == after
    receipt["engine_sha256_after"] = engine_after
    receipt["backend_after"] = backend_after
    if before != after or engine_before != engine_after or engine_after != pair.ENGINE or backend_before != backend_after:
        receipt["passed"] = False
        receipt["integrity_failure"] = "Source/resource/UID/engine/backend changed during native observation"


def run_case(project, role, args, case, directory, deadline, prepared, manifest):
    helper = pair.load_observer(project)
    before = verify_inputs(project, role, manifest, helper)
    write(directory / "inputs-before.json", before)
    require(pair.cache_inventory(directory, strict_consumer=True) == prepared["inputs_before"], "Consumer shader cache changed before launch")
    backend = pair.backend_proof()
    require(pair.sha(args.godot) == pair.ENGINE, "Wrong official engine")
    mode, place = helper.CASES[case]
    output = directory / "raw.json"
    command = [str(args.godot), "--path", str(project), "--rendering-method", "mobile", "--rendering-driver", "vulkan",
               "--audio-driver", "Dummy", "--script", "res://qa/mobile_quality_profile.gd", "--", "--mq-mode=" + mode,
               "--mq-place=" + place, "--mq-weather=" + args.weather, "--mq-frames=60", "--mq-seconds=20",
               "--mq-width=" + str(args.width), "--mq-height=" + str(args.height), "--mq-output=" + str(output)]
    env = dict(os.environ, XDG_DATA_HOME=str(directory / "user-data"), XDG_CACHE_HOME=str(directory / "cache"))
    receipt = {"schema": "orom-lr022-integrated-case-v1", "passed": False, "source_commit": before["identity"]["source_commit"],
               "source_tree": before["identity"]["source_tree"], "observer": OBSERVER, "command": command,
               "backend_before": backend, "engine_sha256_before": pair.ENGINE, "cache_inputs": prepared,
               "manifest_sha256": MANIFEST_SHA256, "scope": SCOPE, "local_invocation": True, "workflow_run_id": None}
    started = time.monotonic()
    try:
        remaining = min(360.0, deadline - started)
        require(remaining >= 60, "Native queue budget exhausted before next case")
        with (directory / "engine.log").open("wb") as log, (directory / "process-memory.jsonl").open("w") as memory:
            child = subprocess.Popen(command, cwd=project, env=env, stdout=log, stderr=subprocess.STDOUT)
            while child.poll() is None and time.monotonic() - started < remaining:
                memory.write(json.dumps(pair.memory(child.pid)) + "\n")
                memory.flush()
                time.sleep(.25)
            timed_out = child.poll() is None
            if timed_out:
                child.kill()
            receipt.update(exit_code=child.wait(), controller_timed_out=timed_out)
        log_text = (directory / "engine.log").read_text(errors="replace")
        require(receipt["exit_code"] == 0 and "OROM_MOBILE_QUALITY_OK" in log_text, "Actual native observation failed/timed out")
        require(not any(token in log_text for token in ("ERROR:", "SCRIPT ERROR:", "Parse Error:",
                    "ObjectDB instances leaked", "resources still in use")), "Native error/resource lifetime failure")
        raw = json.loads(output.read_text())
        summaries = helper.validate_report(raw, case, 60, (args.width, args.height))
        images = []
        for block in raw["blocks"]:
            picture = Path(block["image"]["path"])
            require(picture.parent == directory and picture.is_file(), "Missing original native screenshot")
            images.append({**block["image"], **record(read(picture))})
        write(directory / "summary.json", {"source_commit": receipt["source_commit"], "case": case,
              "weather": args.weather, "adapter": raw["adapter"], "resolution": raw["resolution"],
              "scaled_3d_size_estimate": raw["scaled_3d_size_estimate"], "blocks": summaries, "images": images, "scope": SCOPE})
        receipt["passed"] = True
    except (Refusal, pair.Refusal, helper.Refusal, OSError, ValueError) as error:
        receipt["failure"] = type(error).__name__ + ": " + str(error)
    finally:
        receipt["wall_seconds"] = time.monotonic() - started
        try:
            after = verify_inputs(project, role, manifest, helper)
            write(directory / "inputs-after.json", after)
            finish_integrity(receipt, before, after, pair.ENGINE, pair.sha(args.godot), backend, pair.backend_proof())
        except (Refusal, pair.Refusal, OSError, ValueError) as error:
            receipt["passed"] = False
            receipt["integrity_failure"] = type(error).__name__ + ": " + str(error)
        pair.record_cache_final(receipt, directory, args.cache_seed)
        receipt["outputs"] = {p.name: record(read(p)) for p in directory.iterdir() if p.is_file() and p.name != "proof.json"}
        write(directory / "proof.json", receipt)
    return receipt, before


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    p.add_argument("--baseline", type=Path, required=True)
    p.add_argument("--candidate", type=Path, required=True)
    p.add_argument("--godot", type=Path, required=True)
    p.add_argument("--controller-commit", required=True)
    p.add_argument("--output", type=Path, required=True)
    p.add_argument("--cases", nargs="+", choices=("static-open", "static-village", "walk-village", "drive-stream"), default=["walk-village"])
    p.add_argument("--weather", choices=("fog", "clear"), default="fog")
    p.add_argument("--width", type=int, default=1280)
    p.add_argument("--height", type=int, default=720)
    p.add_argument("--wall-budget", type=float, default=600)
    p.add_argument("--cache-seed-root", type=Path, required=True)
    p.add_argument("--cache-seed-manifest", type=Path, required=True)
    p.add_argument("--cache-evidence-zip", type=Path, required=True)
    args = p.parse_args(argv)
    args.baseline, args.candidate, args.godot, args.output = [x.resolve() for x in (args.baseline, args.candidate, args.godot, args.output)]
    require(args.baseline != args.candidate and not args.output.exists(), "Separate exact views/fresh output required")
    require((args.width, args.height) in ((1280, 720), (2340, 1080)) and 60 <= args.wall_budget <= 600, "Unapproved resolution/budget")
    require(len(set(args.cases)) == len(args.cases), "Duplicate observation case")
    require(re.fullmatch(r"[0-9a-f]{40}", args.controller_commit) is not None, "Exact controller commit required")
    project = Path(__file__).resolve().parents[1]
    manifest_bytes = read(project / MANIFEST_PATH)
    require(sha_bytes(manifest_bytes) == MANIFEST_SHA256, "Changed approved integration input manifest")
    manifest = validate_manifest(json.loads(manifest_bytes))
    require(git(project, "show", args.controller_commit + ":tools/mobile_quality_integration_pair.py") == read(Path(__file__)), "Controller differs from its published Git blob")
    require(git(project, "show", args.controller_commit + ":" + MANIFEST_PATH) == manifest_bytes, "Manifest differs from controller commit")
    verify_manifest_git(args.baseline, manifest)
    initial = [verify_inputs(root, role, manifest, pair.load_observer(root))
               for root, role in ((args.baseline, "source16"), (args.candidate, "integrated"))]
    compare_inputs(*initial)
    args.cache_seed = pair.load_cache_seed(args.cache_seed_root, args.cache_seed_manifest, args.cache_evidence_zip, pair.backend_proof())
    require(not args.output.is_relative_to(args.cache_seed["root"]) and not args.cache_seed["root"].is_relative_to(args.output), "Output overlaps immutable cache evidence")
    args.output.mkdir(parents=True)
    proof = {"schema": "orom-lr022-integrated-pair-v1", "passed": False, "source16": SOURCE16, "integrated": INTEGRATED,
             "trees": TREES, "controller_commit": args.controller_commit, "controller_sha256": sha_bytes(read(Path(__file__))),
             "library_commit": PAIR_COMMIT, "library_sha256": PAIR_SHA256, "observer": OBSERVER,
             "manifest_sha256": MANIFEST_SHA256, "cache_policy": "observed-warm", "scope": SCOPE,
             "native_queue_seconds": args.wall_budget, "workflow_run_id": None, "local_invocation": True, "cases": []}
    deadline = time.monotonic() + args.wall_budget
    try:
        for index, case in enumerate(args.cases):
            paths = [args.output / (f"{index:02d}-{case}-" + role) for role in ("source16", "integrated")]
            caches = pair.prepare_cache_pair(args.cache_seed, paths)
            rows, inputs = [], []
            for root, role, directory in zip((args.baseline, args.candidate), ("source16", "integrated"), paths):
                receipt, before = run_case(root, role, args, case, directory, deadline, caches[str(directory)], manifest)
                rows.append(receipt)
                inputs.append(before)
                proof["cases"].append({"directory": directory.name, "passed": receipt["passed"], "proof_sha256": pair.sha(directory / "proof.json")})
                write(args.output / "proof.json", proof)
                require(receipt["passed"], "Preserved failed native case; no substituted paired result")
            compare_inputs(*inputs)
            require(rows[0]["backend_before"] == rows[1]["backend_before"], "Renderer backend changed between processes")
            require(rows[0]["cache_inputs"]["inputs_before"] == rows[1]["cache_inputs"]["inputs_before"], "Shader cache inputs differed")
            matched = pair.validate_pair(*[json.loads((path / "raw.json").read_text()) for path in paths])
            matched["scope"] = SCOPE
            write(args.output / (f"{index:02d}-{case}-matched.json"), matched)
        proof["passed"] = True
    except (Refusal, pair.Refusal, OSError, ValueError) as error:
        proof["failure"] = type(error).__name__ + ": " + str(error)
    finally:
        try:
            pair.check_seed_unchanged(args.cache_seed)
            proof["original_seed_unchanged"] = True
        except (OSError, pair.Refusal) as error:
            proof["passed"] = False
            proof["original_seed_unchanged"] = False
            proof["seed_failure"] = str(error)
        proof["outputs"] = {path.relative_to(args.output).as_posix(): record(read(path))
                            for path in args.output.glob("*.json") if path.name != "proof.json"}
        write(args.output / "proof.json", proof)
    return 0 if proof["passed"] else 1


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (Refusal, pair.Refusal, OSError, ValueError) as error:
        print("OROM_INTEGRATED_PROFILE_REFUSED " + type(error).__name__ + ": " + str(error), file=sys.stderr)
        raise SystemExit(2)
