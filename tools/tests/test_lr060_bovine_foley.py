#!/usr/bin/env python3
"""Foley source, signal bounds, phase distinction and manifest regression tests."""
import hashlib
import importlib.util
import json
import math
from pathlib import Path
import struct
import sys
import tempfile
import unittest
import wave

ROOT=Path(__file__).resolve().parents[2]
MODULE=importlib.util.spec_from_file_location("orom_foley_bake", ROOT/"tools/bake_lr060_bovine_foley.py")
BAKE=importlib.util.module_from_spec(MODULE)
sys.modules[MODULE.name]=BAKE
MODULE.loader.exec_module(BAKE)


def samples(path):
    with wave.open(str(path),"rb") as w:
        assert w.getnchannels()==1 and w.getsampwidth()==2 and w.getframerate()==22050
        assert w.getcomptype()=="NONE"
        n=w.getnframes()
        return struct.unpack(f"<{n}h",w.readframes(n))


def upper_band_ratio(data):
    # A fixed one-pole residual makes soil/firm/forage distinctions
    # measurable without pretending to be a perceptual listening score.
    lower=residual=total=0.0
    for v in data:
        lower+=.32*(v-lower)
        residual+=(v-lower)**2
        total+=v*v
    return residual/total


def energy(data):
    return sum(x*x for x in data)


class BovineFoley(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.ship=ROOT/"assets/audio/livestock_foley_lr060"
        cls.data={s.name:samples(cls.ship/s.name) for s in BAKE.CLIPS}
        cls.meta=json.loads((cls.ship/"MANIFEST.json").read_text())

    def test_manifest_and_limits(self):
        self.assertEqual(6,len(self.meta["clips"]))
        self.assertEqual(len(self.meta["clips"]),len(list(self.ship.glob("*.wav"))))
        self.assertLessEqual(self.meta["total_wav_bytes"],256*1024)
        self.assertEqual(BAKE.RATE,self.meta["sample_rate_hz"])
        self.assertEqual(hashlib.sha256(Path(BAKE.__file__).read_bytes()).hexdigest(),self.meta["generator_sha256"])
        total=0
        hashes=set()
        for r in self.meta["clips"]:
            path=self.ship/r["file"]
            digest=hashlib.sha256(path.read_bytes()).hexdigest()
            self.assertEqual(digest,r["sha256"])
            self.assertNotIn(digest,hashes)
            hashes.add(digest)
            self.assertEqual(path.stat().st_size,r["bytes"])
            self.assertEqual(len(self.data[r["file"]]),r["frames"])
            total+=path.stat().st_size
        self.assertEqual(total,self.meta["total_wav_bytes"])

    def test_distinct_contact_and_forage_bands(self):
        for kind in ("cow","calf"):
            soil=upper_band_ratio(self.data[kind+"_hoof_soil.wav"])
            firm=upper_band_ratio(self.data[kind+"_hoof_firm.wav"])
            forage=upper_band_ratio(self.data[kind+"_forage.wav"])
            self.assertGreater(firm,soil*2.0)
            self.assertGreater(forage,firm*1.6)
        self.assertGreater(
            upper_band_ratio(self.data["calf_hoof_firm.wav"]),
            upper_band_ratio(self.data["cow_hoof_firm.wav"])*1.2,
        )

    def test_bounded_safe_edges_and_amplitudes(self):
        for spec in BAKE.CLIPS:
            pcm=self.data[spec.name]
            self.assertEqual(0,pcm[0])
            self.assertEqual(0,pcm[-1])
            self.assertLess(max(map(abs,pcm))/32768,.51)
            total=energy(pcm)
            self.assertGreater(total,0)
            self.assertLess(energy(pcm[-len(pcm)//9:])/total,.004)
            self.assertLess(abs(sum(pcm))/len(pcm),45)
            self.assertTrue(math.isfinite(total))
        for suffix in ("_hoof_firm.wav","_hoof_soil.wav","_forage.wav"):
            adult=max(map(abs,self.data["cow"+suffix]))
            calf=max(map(abs,self.data["calf"+suffix]))
            self.assertGreater(adult,1.35*calf)

    def test_rebake_is_byte_identical(self):
        with tempfile.TemporaryDirectory() as tmp:
            generated=Path(tmp)
            BAKE.build(generated)
            for path in sorted(generated.iterdir()):
                self.assertEqual((self.ship/path.name).read_bytes(),path.read_bytes(),path.name)


if __name__=="__main__":
    unittest.main()
