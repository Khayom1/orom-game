#!/usr/bin/env python3
"""Read-only gate for standalone OROM Android Godot resource ZIPs, not APKs."""
import argparse
import hashlib
import hmac
import json
import os
import re
import stat
import struct
import sys
import zipfile
import zlib
from dataclasses import dataclass


@dataclass(frozen=True)
class Limits:
    archive: int = 512 * 2**20
    central: int = 4 * 2**20
    manifest: int = 4 * 2**20
    entries: int = 4096
    member: int = 96 * 2**20
    expanded: int = 768 * 2**20
    metadata: int = 2 * 2**20


class Rejected(Exception):
    """Reports only a fixed reason code, never an input name or payload."""


SHA256 = re.compile(r"[0-9a-f]{64}")
GIT = re.compile(r"[0-9a-f]{40}")
SEGMENT = re.compile(r"[a-zA-Z0-9_@+.][a-zA-Z0-9_@+.-]{0,119}")
DOS = re.compile(r"con|prn|aux|nul|com[1-9]|lpt[1-9]", re.I)
PROFILE = "orom-godot-android-resources-v1"
META_EXT = (".import", ".remap", ".cfg", ".json", ".txt", ".md")
REQUIRED = {
    "project.binary", "THIRD_PARTY_NOTICES.md", ".godot/uid_cache.bin",
    ".godot/global_script_class_cache.cfg", "game/main.gdc",
    "game/main.gd.remap", "game/main.tscn.remap",
}
ASSET_ROOTS = set(
    "audio characters dialogue phone rural rural_fauna rural_vehicle settlement surfaces vehicles visual wildlife".split()
)
IMPORTED = re.compile(
    r"\.godot/imported/[A-Za-z0-9_@+.-]+-[a-f0-9]{32}"
    r"(?:\.[A-Za-z0-9_+-]+)*\.(?:ctex|scn|oggvorbisstr|sample|fontdata|res|mesh)"
)
EXPORTED = re.compile(
    r"\.godot/exported/[0-9]+/export-[a-f0-9]{32}-[A-Za-z0-9_@+.-]+\.(?:scn|res)"
)
RUNTIME_ASSET = (
    ".glb", ".png", ".svg", ".jpg", ".jpeg", ".hdr", ".webp", ".ogg", ".wav",
    ".ttf", ".otf", ".tres",
)
# Case-insensitive and applied only to bounded control/text metadata, not models,
# artwork or audio bytes. The UID cache legitimately keeps inert QA script paths.
PRIVATE_MARKERS = re.compile(
    rb"(?:res://(?:build|tests|tools|docs|\.git|\.codex|\.godot/editor)/|file://|"
    rb"user://[^ \t\r\n\x00]*orom-qa|godot/app_userdata/|"
    rb"(?:^|[\x00 \t\r\n\"'=])(?:[a-z]:/|"
    rb"/(?:home|users|tmp|workspace|private/var|var/folders|mnt|root|run|etc|proc)/))"
)
LOCAL = struct.Struct("<4s5H3I2H")
EOCD = struct.Struct("<4s4H2IH")
DATA_DESCRIPTOR = struct.Struct("<3I")
CHUNK = 256 * 1024


def need(ok, code):
    if not ok:
        raise Rejected(code)


def text_name(name):
    need(isinstance(name, str) and 0 < len(name) <= 240 and name.isascii(), "member_name")
    parts = name.split("/")
    for n, part in enumerate(parts):
        need(
            SEGMENT.fullmatch(part) and not part.endswith(".")
            and (not part.startswith(".") or (n == 0 and part == ".godot"))
            and not DOS.fullmatch(part.split(".")[0]),
            "member_name",
        )
    return parts


def category(name):
    parts = text_name(name)
    lower = name.lower()
    need(not any(part.lower() in {"debug", "test", "tests", "qa", "tmp", "temp",
             "build", "home", "app_userdata", "userdata", "cache", "secrets"} for part in parts[1:]),
         "member_policy")
    need(not any(token in lower for token in ("orom-qa-", ".fixture.", "_fixture.", "_debug.", "-debug.", ".tmp.")),
         "member_policy")
    need(not any(re.match(r"(?i)(?:debug|qa|test|temp|tmp|local)[_-]", part) for part in parts[1:]),
         "member_policy")
    if name in REQUIRED or name == "assets/build_info.json" or name in {"assets/icon.svg.import", "assets/icon.svg"}:
        return
    if IMPORTED.fullmatch(name) or EXPORTED.fullmatch(name):
        return
    if len(parts) == 2 and parts[0] == "game" and name.endswith((".gdc", ".gd.remap", ".tscn.remap", ".tres.remap")):
        return
    if len(parts) == 2 and parts[0] == "shaders" and name.endswith((".gdshader", ".gdshaderinc")):
        return
    if len(parts) >= 3 and parts[0] == "assets" and parts[1] in ASSET_ROOTS:
        if (name.endswith(RUNTIME_ASSET) or name.endswith(".tres.remap")
                or (name.endswith(".import") and name[:-7].endswith(RUNTIME_ASSET))):
            return
        if re.fullmatch(r"assets/rural/baked/(?:bogiston|chashmasor|sarband)_[0-9]{2}\.res", name):
            return
        if name.endswith(".json") and (
            parts[-1] in {"manifest.json", "provenance.json", "asset_manifest.json", "sources.json", "speech.json",
                           "distant_ridges.json"} or parts[1] in {"dialogue", "characters", "wildlife", "audio"}
            or (len(parts) == 4 and parts[2] in {"audio", "instruments", "music"})
        ):
            return
        if parts[-1].startswith("LICENSE") and parts[-1].endswith((".txt", ".md")):
            return
        if name == "assets/audio/NATURE-RECORDING-LICENSES.txt":
            return
    raise Rejected("member_policy")


def names_are_unique(names):
    paths = set()
    fold_to_path = {}
    for name in names:
        category(name)
        need(name not in paths, "duplicate_member")
        paths.add(name)
        at = ""
        for part in name.split("/"):
            at = at + "/" + part if at else part
            need(fold_to_path.setdefault(at.lower(), at) == at, "case_collision")
    for name in paths:
        parts = name.split("/")
        need(not any("/".join(parts[:i]) in paths for i in range(1, len(parts))), "file_prefix_collision")
    return paths


def unique_object(pairs):
    row = {}
    for key, value in pairs:
        need(key not in row, "manifest_duplicate_key")
        row[key] = value
    return row


def pin_match(value, pattern):
    return isinstance(value, str) and pattern.fullmatch(value) is not None


def parse_manifest(raw, manifest_pin, commit, tree, limits):
    need(pin_match(manifest_pin, SHA256) and pin_match(commit, GIT) and pin_match(tree, GIT), "pins")
    need(0 < len(raw) <= limits.manifest, "manifest_bound")
    need(hmac.compare_digest(hashlib.sha256(raw).hexdigest(), manifest_pin), "manifest_hash")
    try:
        doc = json.loads(raw.decode("utf-8"), object_pairs_hook=unique_object)
    except (ValueError, RecursionError):
        raise Rejected("manifest_json") from None
    need(isinstance(doc, dict) and set(doc) == {
        "profile", "source_commit", "source_tree", "archive_sha256", "archive_size", "members"
    }, "manifest_shape")
    need(doc["profile"] == PROFILE and doc["source_commit"] == commit and doc["source_tree"] == tree, "source_pin")
    need(pin_match(doc["archive_sha256"], SHA256) and type(doc["archive_size"]) is int
         and EOCD.size < doc["archive_size"] <= limits.archive, "archive_descriptor")
    rows = doc["members"]
    need(isinstance(rows, list) and 0 < len(rows) <= limits.entries, "member_bound")
    names = []
    expanded = 0
    for row in rows:
        need(isinstance(row, dict) and set(row) == {"path", "size", "sha256"}
             and type(row["size"]) is int and 0 < row["size"] <= limits.member
             and pin_match(row["sha256"], SHA256), "member_descriptor")
        names.append(row["path"])
        expanded += row["size"]
    need(expanded <= limits.expanded, "expanded_bound")
    need(REQUIRED <= names_are_unique(names), "missing_runtime")
    return doc, {row["path"]: row for row in rows}


def read_at(src, at, count):
    src.seek(at)
    data = src.read(count)
    need(len(data) == count, "zip_structure")
    return data


def classic_directory(src, size, limits):
    # Inspect the fixed zero-comment end record before ZipFile can allocate
    # the entire central directory. Reject ZIP64, spanning, wrappers and pads.
    tail = EOCD.unpack(read_at(src, size - EOCD.size, EOCD.size))
    magic, disk, cd_disk, on_disk, count, cd_size, cd_at, comment_len = tail
    need(magic == b"PK\x05\x06" and disk == cd_disk == comment_len == 0
         and on_disk == count and count != 0xffff and cd_at + cd_size + EOCD.size == size, "zip_footer")
    need(0 < count <= limits.entries and count * 46 <= cd_size <= limits.central and cd_at > 0, "central_bound")
    return count, cd_at


def hash_stream(source, n, limit, keep=False):
    need(0 <= n <= limit, "read_bound")
    h = hashlib.sha256()
    result = bytearray()
    read = 0
    while read < n:
        part = source.read(min(CHUNK, n - read))
        need(bool(part), "stream_length")
        h.update(part)
        read += len(part)
        if keep:
            result.extend(part)
    need(not source.read(1), "stream_length")
    return h.hexdigest(), result


def validate_layout(src, entries, cd_at, limits):
    cur = 0
    for entry in sorted(entries, key=lambda e: e.header_offset):
        need(entry.header_offset == cur and cur + LOCAL.size <= cd_at, "local_layout")
        name = entry.filename.encode("ascii")
        flags = entry.flag_bits
        need(not entry.extra and not entry.comment and not entry.is_dir()
             and entry.compress_type in (zipfile.ZIP_STORED, zipfile.ZIP_DEFLATED)
             and not flags & ~0x80e and not entry.external_attr & 0x10
             and stat.S_IFMT(entry.external_attr >> 16) in (0, stat.S_IFREG), "zip_member_type")
        need(0 < entry.file_size <= limits.member and 0 < entry.compress_size <= limits.archive, "zip_member_bound")
        local = LOCAL.unpack(read_at(src, cur, LOCAL.size))
        sig, _, local_flags, method, _, _, crc, packed, plain, name_len, extra_len = local
        need(sig == b"PK\x03\x04" and flags == local_flags and method == entry.compress_type
             and name_len == len(name) and extra_len == 0
             and cur + LOCAL.size + name_len + entry.compress_size <= cd_at
             and read_at(src, cur + LOCAL.size, name_len) == name, "local_header")
        actual = (entry.CRC, entry.compress_size, entry.file_size)
        cur += LOCAL.size + name_len + entry.compress_size
        if flags & 8:
            need(all(v in (0, expect) for v, expect in zip((crc, packed, plain), actual)), "local_descriptor")
            # Godot/ZIP writers may mark a descriptor with PK\x07\x08.
            if read_at(src, cur, 4) == b"PK\x07\x08":
                cur += 4
            need(cur + DATA_DESCRIPTOR.size <= cd_at
                 and DATA_DESCRIPTOR.unpack(read_at(src, cur, DATA_DESCRIPTOR.size)) == actual, "local_descriptor")
            cur += DATA_DESCRIPTOR.size
        else:
            need((crc, packed, plain) == actual, "local_sizes")
    need(cur == cd_at, "local_layout")


def member_digest(src, entry, limit, keep):
    # Also require the raw compression stream to end exactly where its ZIP
    # descriptor says. A CRC over a truncated decompressed prefix is not proof
    # that the packed stream had no hidden tail.
    need(0 < entry.file_size <= limit, "read_bound")
    src.seek(entry.header_offset + LOCAL.size + len(entry.filename))
    left = entry.compress_size
    decoder = (zlib.decompressobj(-zlib.MAX_WBITS)
               if entry.compress_type == zipfile.ZIP_DEFLATED else None)
    h = hashlib.sha256()
    data = bytearray()
    plain = 0
    crc = 0

    def append(block):
        nonlocal plain, crc
        plain += len(block)
        need(plain <= entry.file_size, "member_stream_size")
        crc = zlib.crc32(block, crc)
        h.update(block)
        if keep:
            data.extend(block)

    while left:
        block = src.read(min(CHUNK, left))
        need(bool(block), "zip_read")
        left -= len(block)
        if decoder is None:
            append(block)
            continue
        while block:
            chunk = decoder.decompress(block, min(CHUNK, entry.file_size - plain + 1))
            need(not decoder.unused_data, "deflate_tail")
            tail = decoder.unconsumed_tail
            need(len(tail) < len(block) or bool(chunk), "zip_read")
            append(chunk)
            block = tail
        need(not decoder.eof or left == 0, "deflate_tail")
    if decoder is not None:
        while not decoder.eof:
            chunk = decoder.decompress(b"", min(CHUNK, entry.file_size - plain + 1))
            need(bool(chunk) or decoder.eof, "zip_read")
            append(chunk)
        need(not decoder.unused_data and not decoder.unconsumed_tail, "deflate_tail")
    need(plain == entry.file_size and crc == entry.CRC, "zip_read")
    return h.hexdigest(), data


def private_metadata(path, data):
    def contains(raw):
        normalized = bytes(raw).lower().replace(b"\\", b"/")
        # Match common escaped Windows/JSON separators as well.
        normalized = re.sub(rb"res:/+", b"res://", normalized)
        normalized = re.sub(rb"user:/+", b"user://", normalized)
        return bool(PRIVATE_MARKERS.search(normalized) or (
            path != ".godot/uid_cache.bin" and b"res://qa/" in normalized
        ))

    if contains(data):
        return True
    if path.endswith(".json"):
        try:
            pending = [json.loads(data.decode("utf-8"), object_pairs_hook=unique_object)]
            while pending:
                value = pending.pop()
                if isinstance(value, str) and contains(value.encode("utf-8")):
                    return True
                if isinstance(value, dict):
                    pending.extend(value.keys())
                    pending.extend(value.values())
                elif isinstance(value, list):
                    pending.extend(value)
        except (ValueError, RecursionError):
            raise Rejected("resource_json") from None
    return False


def verify(src, raw, manifest_pin, commit, tree, limits=Limits()):
    doc, expected = parse_manifest(raw, manifest_pin, commit, tree, limits)
    src.seek(0, 2)
    size = src.tell()
    need(size == doc["archive_size"] and size <= limits.archive, "archive_size")
    count, cd_at = classic_directory(src, size, limits)
    src.seek(0)
    digest, _ = hash_stream(src, size, limits.archive)
    need(hmac.compare_digest(digest, doc["archive_sha256"]), "archive_hash")
    try:
        with zipfile.ZipFile(src) as archive:
            entries = archive.infolist()
            need(len(entries) == count and not archive.comment, "central_entries")
            need(all(e.filename == e.orig_filename for e in entries), "member_name")
            paths = names_are_unique([entry.filename for entry in entries])
            need(paths == expected.keys(), "manifest_members")
            need(sum(e.file_size for e in entries) <= limits.expanded, "expanded_bound")
            validate_layout(src, entries, cd_at, limits)
            for entry in entries:
                row = expected[entry.filename]
                need(entry.file_size == row["size"], "member_size")
                is_meta = entry.filename.endswith(META_EXT) or entry.filename in ("project.binary", ".godot/uid_cache.bin")
                sha, data = member_digest(src, entry, limits.metadata if is_meta else limits.member, is_meta)
                need(hmac.compare_digest(sha, row["sha256"]), "member_hash")
                need(not is_meta or not private_metadata(entry.filename, data), "private_metadata")
    except (OSError, EOFError, ValueError, zipfile.BadZipFile, RuntimeError, NotImplementedError,
            UnicodeError, struct.error, zlib.error):
        raise Rejected("zip_read") from None
    # Repeat the exact byte fingerprint after validation, on the same open
    # handle. Not a substitute for a private immutable artifact until promotion.
    src.seek(0)
    again, _ = hash_stream(src, size, limits.archive)
    need(hmac.compare_digest(again, digest), "archive_changed")
    return {"status": "PASS", "profile": PROFILE, "source_commit": commit,
            "source_tree": tree, "archive_sha256": digest, "bytes": size, "members": count}


def open_regular(path):
    need(hasattr(os, 'O_NOFOLLOW') and hasattr(os, 'O_NONBLOCK'), 'platform')
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    try:
        need(stat.S_ISREG(os.fstat(fd).st_mode), "input_type")
        return os.fdopen(fd, "rb")
    except BaseException:
        os.close(fd)
        raise


class QuietParser(argparse.ArgumentParser):
    def error(self, message):
        self.exit(2, '{"status":"REJECTED","reason":"arguments"}\n')


def main(argv=None):
    ap = QuietParser(description=__doc__)
    ap.add_argument("--pack", required=True, metavar="ZIP")
    ap.add_argument("--manifest", required=True, metavar="JSON")
    ap.add_argument("--manifest-sha256", required=True, metavar="PIN")
    ap.add_argument("--source-commit", required=True, metavar="COMMIT")
    ap.add_argument("--source-tree", required=True, metavar="TREE")
    a = ap.parse_args(argv)
    limits = Limits()
    try:
        with open_regular(a.manifest) as manifest, open_regular(a.pack) as pack:
            result = verify(pack, manifest.read(limits.manifest + 1),
                            a.manifest_sha256, a.source_commit, a.source_tree, limits)
    except Rejected as error:
        print(json.dumps({"status": "REJECTED", "reason": str(error)}), file=sys.stderr)
        return 1
    except (OSError, ValueError, struct.error):
        print('{"status":"REJECTED","reason":"read_error"}', file=sys.stderr)
        return 1
    print(json.dumps(result, sort_keys=True))
    return 0


if __name__ == "__main__":
    sys.exit(main())
