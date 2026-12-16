"""Passive source-treatment contract; no engine or checked-in game edits."""
from collections import Counter
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("layout", ROOT / "tools/lr070_minibus_script_layout.py")
layout = importlib.util.module_from_spec(spec)
spec.loader.exec_module(layout)


class ScriptLayoutTest(unittest.TestCase):
    def setUp(self):
        self.scratch = tempfile.TemporaryDirectory()
        self.addCleanup(self.scratch.cleanup)
        self.outer = Path(self.scratch.name).resolve()
        self.source = self.outer / "source"
        (self.source / "game").mkdir(parents=True)
        self.bus = (ROOT / layout.BUS).read_bytes()
        self.art = (ROOT / layout.ART).read_bytes()
        (self.source / layout.BUS).write_bytes(self.bus)
        (self.source / layout.ART).write_bytes(self.art)

    def test_exact_inverse_both_classes_and_preload(self):
        new = layout.transform(self.bus, self.art)
        nested = layout.nested_art(self.art)
        start = new.index(layout.NESTED)
        self.assertEqual(new[:start] + layout.IMPORT + new[start + len(nested):], self.bus)
        recovered = b"".join(x[1:] if x != b"\n" else x
                             for x in nested[len(layout.NESTED):-1].splitlines(keepends=True))
        self.assertEqual(layout.COACH_ROOT + recovered, self.art)
        old = Counter(layout.PRELOAD.findall(self.bus + self.art))
        new_preloads = Counter(layout.PRELOAD.findall(new))
        self.assertEqual(old - new_preloads, Counter({b"res://game/minibus_art.gd": 1}))
        self.assertEqual(new_preloads - old, Counter())

    def test_repeated_outputs_and_pins_are_identical(self):
        a, b = [self.outer / name for name in ("out1", "out2")]
        self.assertEqual(layout.emit(self.source, a), layout.emit(self.source, b))
        files = {p.relative_to(a).as_posix() for p in a.rglob("*") if p.is_file()}
        self.assertEqual(files, {layout.BUS, "source-receipt.json"})
        for f in files:
            self.assertEqual((a / f).read_bytes(), (b / f).read_bytes())
        receipt = json.loads((a / "source-receipt.json").read_bytes())
        self.assertTrue(receipt["retains_original_art_source"])
        self.assertFalse(receipt["native_parity_verified"])
        self.assertFalse(receipt["whole_checkout_verified_by_tool"])
        self.assertFalse(receipt["packed_gdc_verified"])
        self.assertFalse(receipt["speedup_verified"])
        self.assertEqual((self.source / layout.BUS).read_bytes(), self.bus)
        self.assertEqual((self.source / layout.ART).read_bytes(), self.art)

    def test_unapproved_inputs_fail_without_writes(self):
        for name, value in ((layout.BUS, self.bus), (layout.ART, self.art)):
            with self.subTest(name=name):
                (self.source / name).write_bytes(value + b"# change\n")
                dst = self.outer / "denied"
                with self.assertRaisesRegex(ValueError, "stock source hash changed"):
                    layout.emit(self.source, dst)
                self.assertFalse(dst.exists())
                (self.source / name).write_bytes(value)

    def test_no_in_place_ancestor_or_overwrite(self):
        for bad in (self.source, self.source / "overwrite", self.outer, self.outer / "new" / "missing"):
            with self.subTest(path=bad), self.assertRaises(ValueError):
                layout.emit(self.source, bad)
        dst = self.outer / "existing"
        dst.mkdir()
        (dst / "note").write_text("untouched")
        with self.assertRaises(ValueError):
            layout.emit(self.source, dst)
        self.assertEqual((dst / "note").read_text(), "untouched")

    def test_no_symlink_inputs_scopes_or_output(self):
        art = self.source / layout.ART
        art.unlink()
        delegated = self.outer / "old_art"
        delegated.write_bytes(self.art)
        art.symlink_to(delegated)
        out = self.outer / "out"
        with self.assertRaises(ValueError):
            layout.emit(self.source, out)
        self.assertFalse(out.exists())
        art.unlink()
        art.write_bytes(self.art)
        alias = self.outer / "alias"
        alias.symlink_to(self.source)
        with self.assertRaises(ValueError):
            layout.emit(self.source, alias / "attempt")
        self.assertFalse((self.source / "attempt").exists())


if __name__ == "__main__":
    unittest.main()
