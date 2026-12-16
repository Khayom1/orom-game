"""Synthetic read-only tests; no real artifact, credentials, or writes."""
import contextlib
import dataclasses
import hashlib
import io
import json
from pathlib import Path
import stat
import struct
import sys
import unittest
from unittest import mock
import warnings
import zipfile
import zlib

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import check_android_resource_pack as gate

COMMIT = "1" * 40
TREE = "2" * 40
GOOD = (
    [(name, b"placeholder resource") for name in sorted(gate.REQUIRED - {".godot/uid_cache.bin"})]
    + [
        (".godot/uid_cache.bin", b"\x00res://qa/test_house.gd\x00res://game/main.gd"),
        (".godot/imported/icon.svg-"+"a"*32+".ctex", b"sample pixels"),
        (".godot/exported/133200997/export-"+"b"*32+"-main.scn", b"sample scene"),
        ("assets/audio/foley/latch.ogg.import", b'[remap]\npath="res://.godot/imported/latch.ogg-' + b'c'*32 + b'.oggvorbisstr"\n'),
        ("assets/rural/baked/bogiston_00.res", b"sample bake"),
        ("assets/build_info.json", b'{"origin":"independent build fixture"}'),
        ("shaders/water.gdshader", b"shader_type spatial;"),
    ]
)


def sha(blob):
    return hashlib.sha256(blob).hexdigest()


class Pipe(io.BytesIO):
    def seek(self, *_):
        raise io.UnsupportedOperation


def make_pack(items, *, kind=zipfile.ZIP_DEFLATED, pipe=False, comment=b""):
    dst = Pipe() if pipe else io.BytesIO()
    with warnings.catch_warnings():
        warnings.simplefilter("ignore", UserWarning)
        with zipfile.ZipFile(dst, "w", compression=kind) as pack:
            for name, data in items:
                pack.writestr(name, data)
            pack.comment = comment
    return dst.getvalue()


def make_doc(items, archive):
    return {"profile": gate.PROFILE, "source_commit": COMMIT, "source_tree": TREE,
            "archive_sha256": sha(archive), "archive_size": len(archive),
            "members": [{"path": row.filename if isinstance(row, zipfile.ZipInfo) else row,
                         "size": len(data), "sha256": sha(data)} for row, data in items]}


class PackGateTest(unittest.TestCase):
    def check_pack(self, items=GOOD, *, pack=None, mutate=None, limits=gate.Limits()):
        if pack is None:
            pack = make_pack(items)
        doc = make_doc(items, pack)
        if mutate:
            mutate(doc)
        raw = json.dumps(doc).encode()
        return gate.verify(io.BytesIO(pack), raw, sha(raw), COMMIT, TREE, limits)

    def test_known_pack_profiles_and_descriptor(self):
        for packing in (make_pack(GOOD), make_pack(GOOD, pipe=True),
                        make_pack(GOOD, kind=zipfile.ZIP_STORED)):
            with self.subTest(size=len(packing)):
                self.assertEqual(self.check_pack(pack=packing), {
                    "status": "PASS", "profile": gate.PROFILE, "source_commit": COMMIT,
                    "source_tree": TREE, "archive_sha256": sha(packing),
                    "bytes": len(packing), "members": len(GOOD)})

    def test_bad_manifest_pin_never_touches_archive(self):
        class NeverRead:
            def seek(self, *_):
                raise AssertionError("untrusted manifest must stop before archive access")
        with self.assertRaisesRegex(gate.Rejected, "^manifest_hash$"):
            gate.verify(NeverRead(), b"{}", sha(b"other"), COMMIT, TREE)

    def test_commit_and_tree_pin(self):
        for field in ("source_commit", "source_tree"):
            with self.subTest(field=field), self.assertRaisesRegex(gate.Rejected, "^source_pin$"):
                self.check_pack(mutate=lambda doc: doc.update({field: "3"*40}))

    def test_archive_size_and_hash(self):
        with self.assertRaisesRegex(gate.Rejected, "^archive_size$"):
            self.check_pack(mutate=lambda d: d.update(archive_size=d["archive_size"] + 1))
        with self.assertRaisesRegex(gate.Rejected, "^archive_hash$"):
            self.check_pack(mutate=lambda d: d.update(archive_sha256="0"*64))

    def test_same_archive_but_wrong_member_hash_size_or_inventory(self):
        mutations = (
            ("member_hash", lambda d: d["members"][-1].update(sha256="0"*64)),
            ("member_size", lambda d: d["members"][-1].update(size=d["members"][-1]["size"]+1)),
            ("manifest_members", lambda d: d["members"].pop()),
        )
        for reason, mutation in mutations:
            with self.subTest(reason=reason), self.assertRaisesRegex(gate.Rejected, "^"+reason+"$"):
                self.check_pack(mutate=mutation)

    def test_missing_minimum_runtime_member(self):
        items = [(n, d) for n,d in GOOD if n != "project.binary"]
        with self.assertRaisesRegex(gate.Rejected, "^missing_runtime$"):
            self.check_pack(items)

    def test_duplicate_manifest_key(self):
        raw = b'{"profile":"x","profile":"y"}'
        with self.assertRaisesRegex(gate.Rejected, "^manifest_duplicate_key$"):
            gate.verify(io.BytesIO(), raw, sha(raw), COMMIT, TREE)

    def test_all_sizes_bounded_without_large_fixture(self):
        for field, value, reason in (
            ("manifest", 32, "manifest_bound"), ("archive", 64, "archive_descriptor"),
            ("entries", 6, "member_bound"), ("member", 8, "member_descriptor"),
            ("expanded", 80, "expanded_bound"), ("central", 64, "central_bound"),
            ("metadata", 12, "read_bound"),
        ):
            with self.subTest(field=field), self.assertRaisesRegex(gate.Rejected, "^"+reason+"$"):
                self.check_pack(limits=dataclasses.replace(gate.Limits(), **{field:value}))

    def test_archive_directory_count_bound_even_if_declared_inventory_is_small(self):
        items = GOOD + [("assets/dialogue/extra.json", b"{}")]
        with self.assertRaisesRegex(gate.Rejected, "^central_bound$"):
            self.check_pack(pack=make_pack(items), limits=dataclasses.replace(gate.Limits(), entries=len(GOOD)))

    def test_qa_and_local_worktree_entries_rejected_even_with_matching_pins(self):
        for path in (
            "build/home/example/data/godot/app_userdata/project/OROM-qa-example.json",
            "build/ridge-save.json", "build/old_layout.gd.remap", "qa/world_save_session_test.gdc",
            "assets/audio/home/synthetic.ogg", "assets/audio/hidden_debug.ogg",
            ".godot/imported/stray.cfg", "debug.keystore", "script.gd", "project.godot",
        ):
            with self.subTest(path=path), self.assertRaises(gate.Rejected):
                self.check_pack(GOOD+[(path,b"synthetic")])

    def test_invalid_path_tokens_checked_before_unpack(self):
        for token in (
            "../outside", "assets/audio/../x.ogg", "/assets/audio/a.ogg",
            "assets/audio//a.ogg", "assets\\audio\\a.ogg", "assets/audio/a.ogg\x00x",
            "assets/audio/NUL.ogg", "assets/audio/file.", "assets/audio/x\ty.ogg",
            "assets/audio/ҳ.ogg", ".git/config", "foo:bar", "assets/audio/",
        ):
            with self.subTest(token=token), self.assertRaisesRegex(gate.Rejected, "^member_name$"):
                gate.text_name(token)

    def test_duplicate_case_and_file_prefix_collisions(self):
        for more, reason in (
            ([GOOD[-1]], "duplicate_member"),
            ([("assets/audio/News.ogg", b"a"),("assets/audio/news.ogg", b"b")], "case_collision"),
            ([("assets/audio/Foley/second.ogg", b"a")], "case_collision"),
            ([("assets/audio/song.ogg", b"a"),("assets/audio/song.ogg/child.ogg", b"b")], "file_prefix_collision"),
        ):
            with self.subTest(reason=reason), self.assertRaisesRegex(gate.Rejected, "^"+reason+"$"):
                self.check_pack(GOOD+more)

    def test_eocd_padding_comment_and_wrapped_file(self):
        plain = make_pack(GOOD)
        for archive in (plain+b"x", b"x"+plain, make_pack(GOOD, comment=b"unsolicited metadata")):
            with self.subTest(size=len(archive)), self.assertRaisesRegex(gate.Rejected, "^zip_footer$"):
                self.check_pack(pack=archive)

    def test_symlink_or_extra_metadata(self):
        name = "assets/audio/untrusted.ogg"
        link = zipfile.ZipInfo(name)
        link.create_system = 3
        link.external_attr = (stat.S_IFLNK | 0o777) << 16
        extra = zipfile.ZipInfo(name)
        extra.extra = struct.pack("<2H", 0x5455, 0)
        for item in (link, extra):
            with self.subTest(item=item.external_attr), self.assertRaisesRegex(gate.Rejected, "^zip_member_type$"):
                self.check_pack(GOOD+[(item,b"dummy")])

    def test_local_header_name_disagreement(self):
        archive = bytearray(make_pack(GOOD))
        archive[gate.LOCAL.size] = 0x58
        with self.assertRaisesRegex(gate.Rejected, "^local_header$"):
            self.check_pack(pack=bytes(archive))

    def test_crc_corruption_refused_under_matching_whole_zip_pin(self):
        archive = bytearray(make_pack(GOOD, kind=zipfile.ZIP_STORED))
        offset = archive.index(b"placeholder resource")
        archive[offset] ^= 1
        with self.assertRaisesRegex(gate.Rejected, "^zip_read$"):
            self.check_pack(pack=bytes(archive))

    def test_sensitive_markers_in_metadata_and_decoded_json(self):
        cases = (
            b'{"p":"res://build/home/example/QA.json"}',
            b'{"p":"\\u002fworkspace\\u002fexample"}',
            b'{"p":"res://qa/check.gd"}',
            b'{"p":"user://OROM-qa-example.json"}',
            b'{"p":"C:\\\\Users\\\\fixture\\\\x.log"}',
        )
        for data in cases:
            with self.subTest(data=data), self.assertRaisesRegex(gate.Rejected, "^private_metadata$"):
                self.check_pack(GOOD+[("assets/audio/fauna/a.json",data)])
        with self.assertRaisesRegex(gate.Rejected, "^private_metadata$"):
            self.check_pack([(n,b"res://build/outside" if n==".godot/uid_cache.bin" else d) for n,d in GOOD])

    def test_deflate_entire_member_is_stream_verified(self):
        items = GOOD+[("assets/audio/window.ogg", b"tiny valid waveform fixture"*12000)]
        result = self.check_pack(items)
        self.assertEqual(result["members"], len(items))

    def test_deflate_must_end_without_surplus(self):
        data = b"sandbox sample"
        compressed = zlib.compress(data, wbits=-15) + b"x"
        entry = zipfile.ZipInfo("x")
        entry.header_offset = 0
        entry.compress_type = zipfile.ZIP_DEFLATED
        entry.file_size = len(data)
        entry.compress_size = len(compressed)
        entry.CRC = zlib.crc32(data)
        with self.assertRaisesRegex(gate.Rejected, "^deflate_tail$"):
            gate.member_digest(io.BytesIO(bytes(gate.LOCAL.size + 1) + compressed), entry, 64, False)

    def test_cli_never_echoes_paths_or_payloads_on_io_failure(self):
        argv = ["--pack","DO_NOT_ECHO.zip","--manifest","SECRET_FIXTURE.json",
                "--manifest-sha256",sha(b""),"--source-commit",COMMIT,"--source-tree",TREE]
        out, err = io.StringIO(), io.StringIO()
        with mock.patch.object(gate.os, "open", side_effect=PermissionError("SECRET_FIXTURE.json")):
            with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
                self.assertEqual(gate.main(argv), 1)
        self.assertEqual(out.getvalue(), "")
        self.assertEqual(json.loads(err.getvalue()), {"status":"REJECTED", "reason":"read_error"})

    def test_cli_unknown_arg_never_echoes_value(self):
        err = io.StringIO()
        with contextlib.redirect_stderr(err), self.assertRaises(SystemExit) as raised:
            gate.main(["--SECRET_FIXTURE"])
        self.assertEqual(raised.exception.code, 2)
        self.assertEqual(json.loads(err.getvalue()), {"status":"REJECTED","reason":"arguments"})


if __name__ == "__main__":
    unittest.main()
