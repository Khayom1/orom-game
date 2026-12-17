#!/usr/bin/env python3
"""Portable texture-only GLB transport; not an engine importer or APK format."""
from __future__ import annotations

import argparse
from collections import Counter
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import stat
import struct
import sys
import tempfile
import zipfile

SCHEMA = "orom.texture-pool/1"
MAX_OBJECT = 64 << 20
MAX_BATCH = 1 << 30
MAX_ARCHIVE = MAX_BATCH + (16 << 20)
MAX_JSON = 4 << 20
MAX_OBJECTS = 1024
MAX_IMAGES = 512
MAX_ENTRIES = 16384
EOCD = struct.Struct("<4sHHHHIIH")
NAME = re.compile(r"[A-Za-z0-9][A-Za-z0-9_-]{0,79}\.glb")
DIGEST = re.compile(r"[0-9a-f]{64}")
RESERVED = {"AUX", "NUL", "CON", "PRN"} | {
    prefix + str(n) for prefix in ("COM", "LPT") for n in range(10)
}
TYPES = {
    "image/png": b"\x89PNG\r\n\x1a\n",
    "image/jpeg": b"\xff\xd8\xff",
    "image/ktx2": b"\xabKTX 20\xbb\r\n\x1a\n",
    "image/webp": b"RIFF",
}


def need(condition, message):
    if not condition:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def exact_int(value, low, high):
    return type(value) is int and low <= value <= high


def valid_name(s):
    return (type(s) is str and NAME.fullmatch(s) is not None
            and s[:-4].upper() not in RESERVED)


def valid_hash(s):
    return type(s) is str and DIGEST.fullmatch(s) is not None


def strict_json(data):
    def pairs(items):
        result = {}
        for k, v in items:
            need(k not in result, "duplicate JSON key")
            result[k] = v
        return result

    def bad_constant(_):
        raise ValueError("non-finite JSON value")

    return json.loads(data.decode("utf-8"), object_pairs_hook=pairs,
                      parse_constant=bad_constant)


def image_ranges(glb):
    """Validate our supported embedded GLB v2 subset; return exact 0-based slices."""
    n = len(glb)
    need(28 <= n <= MAX_OBJECT and struct.unpack_from("<4sII", glb) == (b"glTF", 2, n),
         "invalid GLB header")
    jlen, jtype = struct.unpack_from("<I4s", glb, 12)
    start = 28 + jlen
    need(jtype == b"JSON" and 0 < jlen <= MAX_JSON and jlen % 4 == 0 and start <= n,
         "invalid GLB JSON chunk")
    doc = strict_json(glb[20:20+jlen])
    need(isinstance(doc, dict), "invalid GLB document")
    blen, btype = struct.unpack_from("<I4s", glb, 20+jlen)
    need(btype == b"BIN\0" and blen % 4 == 0 and start + blen == n,
         "only one canonical BIN chunk is supported")
    buffers = doc.get("buffers")
    need(isinstance(buffers, list) and len(buffers) == 1 and
         isinstance(buffers[0], dict) and "uri" not in buffers[0] and
         exact_int(buffers[0].get("byteLength"), max(0, blen-3), blen),
         "only one embedded buffer is supported")
    bound = buffers[0]["byteLength"]
    views, images = doc.get("bufferViews", []), doc.get("images", [])
    need(isinstance(views, list) and isinstance(images, list) and len(images) <= MAX_IMAGES,
         "invalid GLB views or images")
    ranges = set()
    for im in images:
        need(isinstance(im, dict) and "uri" not in im
             and exact_int(im.get("bufferView"), 0, len(views)-1),
             "only embedded image bufferViews are supported")
        v = views[im["bufferView"]]
        need(isinstance(v, dict), "malformed image bufferView")
        offset, size = v.get("byteOffset", 0), v.get("byteLength")
        need(exact_int(v.get("buffer"), 0, 0) and exact_int(offset, 0, bound)
             and exact_int(size, 1, bound-offset), "image bufferView out of bounds")
        mime = im.get("mimeType")
        a, b = start + offset, start + offset + size
        need(isinstance(mime, str) and mime in TYPES and glb[a:min(b, a+12)].startswith(TYPES[mime])
             and (mime != "image/webp" or glb[a+8:min(b, a+12)] == b"WEBP"),
             "unsupported or mismatched image type")
        ranges.add((a, b))
    spans = sorted(ranges)
    need(all(b <= c for (_, b), (c, _) in zip(spans, spans[1:])),
         "intersecting image regions")
    return spans


def read_source(p):
    need(stat.S_ISREG(p.stat().st_mode), "input is not a regular file")
    with p.open("rb") as src:
        s = os.fstat(src.fileno())
        need(stat.S_ISREG(s.st_mode) and 0 < s.st_size <= MAX_OBJECT, "invalid model file")
        data = src.read(MAX_OBJECT + 1)
        need(len(data) == s.st_size, "model changed during read")
        return data


def put(z, name, raw):
    info = zipfile.ZipInfo(name, (1980, 1, 1, 0, 0, 0))
    info.create_system = 3
    info.external_attr = 0o100644 << 16
    z.writestr(info, raw, compress_type=zipfile.ZIP_DEFLATED, compresslevel=6)


def make_archive(paths, archive, naive=None):
    names = [p.name for p in paths]
    need(0 < len(paths) <= MAX_OBJECTS and all(map(valid_name, names))
         and len(set(n.casefold() for n in names)) == len(names), "unsafe or duplicate GLB names")
    occurrences = Counter()
    unique_sizes = {}
    total, texture_bytes, models = 0, 0, []
    # Determine sharing before stripping any bytes: unique images stay in their GLB.
    for p in sorted(paths, key=lambda p: p.name):
        raw = read_source(p)
        total += len(raw)
        need(total <= MAX_BATCH, "input batch exceeds size limit")
        spans = []
        for a, b in image_ranges(raw):
            digest = sha(memoryview(raw)[a:b])
            spans.append((a, b, digest))
            occurrences[digest] += 1
            unique_sizes[digest] = b-a
            texture_bytes += b-a
        models.append((p, len(raw), sha(raw), spans))
        if naive is not None:
            put(naive, p.name, raw)
    pool = {h for h, c in occurrences.items() if c > 1}
    need(len(pool) + len(models) + 1 <= MAX_ENTRIES, "too many archive members")
    stored = set()
    records = []
    with zipfile.ZipFile(archive, "w", allowZip64=False) as z:
        for p, size, digest, spans in models:
            raw = read_source(p)
            need(len(raw) == size and sha(raw) == digest, "model changed between passes")
            literal = bytearray()
            cursor, parts = 0, []
            for a, b, h in spans:
                if h not in pool:
                    continue
                literal.extend(memoryview(raw)[cursor:a])
                cursor = b
                if h not in stored:
                    put(z, "tex/" + h, raw[a:b])
                    stored.add(h)
                parts.append([a, h])
            literal.extend(memoryview(raw)[cursor:])
            put(z, "glb/" + p.name, literal)
            records.append({"name": p.name, "bytes": size, "sha256": digest, "textures": parts})
        payload = json.dumps({"schema": SCHEMA, "models": records},
                             sort_keys=True, separators=(",", ":")).encode("ascii")
        need(len(payload) <= MAX_JSON, "manifest too large")
        put(z, "manifest.json", payload)
    return {
        "input_bytes": total,
        "texture_ranges": sum(occurrences.values()),
        "texture_range_bytes": texture_bytes,
        "unique_texture_payloads": len(occurrences),
        "pooled_payloads": len(pool),
        "pooled_duplicate_payload_bytes_removed":
            sum((occurrences[h]-1)*unique_sizes[h] for h in pool),
    }


def zip_bounds(src):
    # Require a standard single-disk ZIP with no comment, arbitrary prefix, or
    # Zip64 records. Bound the central directory before ZipFile allocates it.
    size = src.seek(0, os.SEEK_END)
    need(EOCD.size < size <= MAX_ARCHIVE, "archive size out of bounds")
    src.seek(-EOCD.size, os.SEEK_END)
    tag, disk, dir_disk, local, total, n, offset, comment = EOCD.unpack(src.read(EOCD.size))
    need(tag == b"PK\x05\x06" and disk == dir_disk == comment == 0 and
         local == total and 0 < total <= MAX_ENTRIES and 0 < n <= MAX_JSON and
         offset + n + EOCD.size == size, "invalid or unbounded ZIP central directory")
    return offset, total


def recover(src, write=None):
    offset, count = zip_bounds(src)
    with zipfile.ZipFile(src, "r") as z:
        items = z.infolist()
        info = {i.filename: i for i in items}
        need(len(info) == len(items) == count and min(i.header_offset for i in items) == 0
             and len({i.header_offset for i in items}) == count
             and all(i.orig_filename == i.filename and not i.is_dir() and
                     not i.flag_bits & 1 and stat.S_IFMT(i.external_attr >> 16) != stat.S_IFLNK and
                     i.compress_type in (zipfile.ZIP_STORED, zipfile.ZIP_DEFLATED) and
                     0 <= i.header_offset < offset and 0 <= i.file_size <= MAX_OBJECT
                     for i in items)
             and sum(i.file_size for i in items) <= MAX_BATCH + MAX_JSON,
             "unsafe, duplicate, or oversized ZIP inventory")
        manifest_name = "manifest.json"
        need(manifest_name in info and 0 < info[manifest_name].file_size <= MAX_JSON,
             "missing or oversized manifest")
        m = strict_json(z.read(manifest_name))
        need(isinstance(m, dict) and set(m) == {"schema", "models"} and m["schema"] == SCHEMA
             and isinstance(m["models"], list) and 0 < len(m["models"]) <= MAX_OBJECTS,
             "invalid manifest")
        expected, names, refs = {manifest_name}, set(), Counter()
        total, descriptors = 0, []
        # Validate all metadata and exact filenames before any optional output.
        for row in m["models"]:
            need(isinstance(row, dict) and set(row) == {"name", "bytes", "sha256", "textures"},
                 "invalid model entry")
            name, size, h, textures = (row[k] for k in ("name", "bytes", "sha256", "textures"))
            need(valid_name(name) and name.casefold() not in names
                 and exact_int(size, 1, MAX_OBJECT) and valid_hash(h)
                 and isinstance(textures, list) and len(textures) <= MAX_IMAGES,
                 "unsafe or malformed GLB output")
            names.add(name.casefold())
            target = "glb/" + name
            expected.add(target)
            total += size
            need(total <= MAX_BATCH and target in info, "missing literal GLB or oversized batch")
            prev_end, pooled = 0, 0
            for segment in textures:
                need(isinstance(segment, list) and len(segment) == 2, "invalid texture segment")
                start, k = segment
                need(exact_int(start, prev_end, size-1) and valid_hash(k),
                     "invalid texture offset or hash")
                ref = "tex/" + k
                need(ref in info and exact_int(info[ref].file_size, 1, size-start),
                     "missing or oversized texture")
                prev_end = start + info[ref].file_size
                pooled += info[ref].file_size
                refs[k] += 1
                expected.add(ref)
            need(info[target].file_size == size - pooled, "inconsistent model byte count")
            descriptors.append((target, name, size, h, textures))
        need(expected == set(info) and all(n > 1 for n in refs.values()),
             "unexpected archive member or unused sharing")
        for target, name, size, h, textures in descriptors:
            literal = z.read(target)
            data, lo, recovered = bytearray(), 0, set()
            for a, k in textures:
                gap = a - len(data)
                need(0 <= gap <= len(literal)-lo, "invalid literal gap")
                data.extend(memoryview(literal)[lo:lo+gap])
                lo += gap
                tex = z.read("tex/" + k)
                need(sha(tex) == k, "texture checksum mismatch")
                data.extend(tex)
                recovered.add((a, a + len(tex)))
            data.extend(memoryview(literal)[lo:])
            need(len(data) == size and sha(data) == h, "rehydrated GLB checksum or size mismatch")
            need(recovered.issubset(image_ranges(data)), "archive pooled non-texture bytes")
            if write is not None:
                write(name, data)
        return {"schema": SCHEMA, "models": len(descriptors), "restored_bytes": total,
                "mode": "texture-only offline transport", "content_verified": True,
                "source_files": [{"name": name, "bytes": size, "sha256": h}
                                 for _, name, size, h, _ in descriptors]}


def file_digest(src):
    src.seek(0)
    digest = hashlib.sha256()
    for page in iter(lambda: src.read(1 << 20), b""):
        digest.update(page)
    return digest.hexdigest()


def archive_receipt(src, expected_hash=None, write=None):
    size = src.seek(0, os.SEEK_END)
    need(size <= MAX_ARCHIVE, "archive too large")
    digest = file_digest(src)
    need(expected_hash is None or digest == expected_hash, "archive SHA-256 mismatch")
    report = recover(src, write)
    need(file_digest(src) == digest, "archive changed during verification")
    return {**report, "archive_bytes": size, "archive_sha256": digest}


def compare_and_pack(args):
    with tempfile.TemporaryFile() as packed, tempfile.TemporaryFile() as normal:
        with zipfile.ZipFile(normal, "w", allowZip64=False) as baseline:
            stats = make_archive(args.glb, packed, baseline if args.compare_zip else None)
        report = {**archive_receipt(packed), **stats}
        if args.compare_zip:
            n = normal.seek(0, os.SEEK_END)
            report.update(ordinary_zip_bytes=n, zip_savings_bytes=n - report["archive_bytes"])
        packed.seek(0)
        # Never overwrite an existing archive, original GLB, or symlink.
        with args.archive.open("xb") as out:
            shutil.copyfileobj(packed, out)
        return report


def unpack(args):
    need(not os.path.lexists(args.dest), "unpack destination must not exist")
    with tempfile.TemporaryDirectory(prefix=".glb-staging-", dir=args.dest.parent) as temp:
        def put_restored(name, raw):
            with (Path(temp) / name).open("xb") as f:
                f.write(raw)

        with args.archive.open("rb") as src:
            report = archive_receipt(src, args.sha256, put_restored)
        # Publish only after every restored file validates. Create the new
        # output directory exclusively; never overwrite an existing destination.
        args.dest.mkdir(mode=0o700)
        for item in sorted(Path(temp).iterdir()):
            with item.open("rb") as inp, (args.dest / item.name).open("xb") as out:
                shutil.copyfileobj(inp, out)
        return report


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__)
    sub = p.add_subparsers(dest="cmd", required=True)
    make = sub.add_parser("pack")
    make.add_argument("--compare-zip", action="store_true", help="measure byte comparison to ordinary ZIP")
    make.add_argument("archive", type=Path)
    make.add_argument("glb", metavar="GLB", type=Path, nargs="+")
    for cmd in ("verify", "unpack"):
        job = sub.add_parser(cmd)
        job.add_argument("--sha256", help="expected archive SHA-256 (from a trusted source)")
        job.add_argument("archive", type=Path)
        if cmd == "unpack":
            job.add_argument("dest", type=Path, help="new directory for rehydrated GLB files")
    args = p.parse_args(argv)
    try:
        if args.cmd == "pack":
            report = compare_and_pack(args)
        else:
            need(args.sha256 is None or valid_hash(args.sha256), "invalid expected SHA-256")
            if args.cmd == "unpack":
                report = unpack(args)
            else:
                with args.archive.open("rb") as src:
                    report = archive_receipt(src, args.sha256)
        print(json.dumps(report, sort_keys=True, indent=2))
        return 0
    except (OSError, ValueError, RuntimeError, RecursionError, KeyError,
            struct.error, zipfile.BadZipFile, zipfile.LargeZipFile) as exc:
        print("error: " + str(exc), file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
