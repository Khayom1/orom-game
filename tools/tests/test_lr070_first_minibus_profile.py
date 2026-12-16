#!/usr/bin/env python3
"""Verify passive scratch instrumentation is exact-pin and output-only."""
import importlib.util
import os
from pathlib import Path
import tempfile
import unittest

ROOT=Path(__file__).resolve().parents[2]
SPEC=importlib.util.spec_from_file_location("orom_first_minibus_profile",ROOT/"tools/lr070_first_minibus_profile.py")
PROBE=importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(PROBE)
STOCK=Path(os.environ.get("LR070_STOCK_SOURCE",str(ROOT)))


class ColdProbe(unittest.TestCase):
    def snapshots(self):
        return {k:(STOCK/k).read_bytes() for k in PROBE.PINNED}

    def _copy(self,root):
        root.mkdir()
        for label,raw in self.snapshots().items():
            write=root/label
            write.parent.mkdir(exist_ok=True)
            write.write_bytes(raw)

    def test_exact_source_only_two_overlay_files(self):
        before=self.snapshots()
        with tempfile.TemporaryDirectory() as tmp:
            dest=Path(tmp)/"new_probe"
            receipt=PROBE.prepare(STOCK,dest)
            self.assertEqual(receipt["stock_commit"],"f5a17e69f716eb12f6d90bfa97c8aa8c53fa79e8")
            self.assertEqual({PROBE.PARK,PROBE.BUS,"probe-manifest.json"},
                             {p.relative_to(dest).as_posix() for p in dest.rglob("*") if p.is_file()})
            for path,sha in receipt["overlays_sha256"].items():
                self.assertEqual(PROBE.digest((dest/path).read_bytes()),sha)
                self.assertNotEqual((dest/path).read_bytes(),before[path])
        self.assertEqual(before,self.snapshots())

    def test_changed_uninstrumented_builder_stops_before_output(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            stock=root/"stock"
            dest=root/"out"
            self._copy(stock)
            path=stock/PROBE.ART
            path.write_bytes(path.read_bytes()+b"\n")
            with self.assertRaisesRegex(PROBE.ProbeError,"source fingerprint mismatch"):
                PROBE.prepare(stock,dest)
            self.assertFalse(dest.exists())

    def test_neighbor_or_destination_symlink_cannot_be_written(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            stock=root/"stock"
            self._copy(stock)
            with self.assertRaisesRegex(PROBE.ProbeError,"outside"):
                PROBE.prepare(stock,stock/"new")
            self.assertFalse((stock/"new").exists())
            dest=root/"alias"
            dest.symlink_to(root/"elsewhere")
            with self.assertRaisesRegex(PROBE.ProbeError,"outside"):
                PROBE.prepare(stock,dest)
            self.assertFalse((root/"elsewhere").exists())

    def test_missing_or_duplicate_anchor_not_applied(self):
        with self.assertRaisesRegex(PROBE.ProbeError,"anchor"):
            PROBE.insert_once("demo","missing","new")
        with self.assertRaisesRegex(PROBE.ProbeError,"anchor"):
            PROBE.insert_once("demo demo","demo","new")

    def test_existing_actions_counts_and_target_scope(self):
        before=self.snapshots()
        park=PROBE.parking_overlay(before[PROBE.PARK].decode())
        bus=PROBE.minibus_overlay(before[PROBE.BUS].decode())
        # Actual load, attach and save entry points stay byte-present and
        # stage observations are not additional vehicle/audio creation.
        for piece in ("load(spec.model)","add_child(car)","save.attach_vehicle(car)","attached.emit(car)"):
            self.assertEqual(park.count(piece),before[PROBE.PARK].decode().count(piece),piece)
        for piece in ("Coach.new().build","_create_audio()","_create_gauges()","panel.setup"):
            self.assertEqual(bus.count(piece),before[PROBE.BUS].decode().count(piece),piece)
        self.assertIn('bay.id=="pool_sarband_02"',park)
        self.assertIn('ResourceLoader.has_cached(spec.model)',park)
        self.assertIn('get_meta("lr070_probe_cold",false)',bus)
        self.assertNotIn("load_threaded_request",park)
        self.assertNotIn("PackedScene",park)


if __name__=="__main__":
    unittest.main()
