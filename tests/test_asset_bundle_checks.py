"""Archive fixtures, not playable resources or audio/visual acceptance."""
import io
import json
import unittest
from zipfile import ZipFile

from tools.asset_bundle_checks import FAUNA_SAMPLES, cabin_instruments, fauna_audio, imported_asset


class QualityResourceArchiveTests(unittest.TestCase):
    def archive(self, missing=None, wrong_target=None, header=b"RSRC"):
        memory = io.BytesIO()
        with ZipFile(memory, "w") as archive:
            samples = [{"file": name, "channels": 1, "sample_rate": 24000,
                        "bits_per_sample": 16, "loop": False, "sha256": "a" * 64}
                       for name in FAUNA_SAMPLES]
            archive.writestr("assets/assets/audio/fauna/manifest.json", json.dumps({
                "license": "CC0-1.0", "sample_count": 9, "samples": samples}))
            for name in FAUNA_SAMPLES:
                target = f"res://.godot/imported/{name}-{'a'*32}.sample"
                mapped = wrong_target if wrong_target and name == FAUNA_SAMPLES[0] else target
                archive.writestr("assets/assets/audio/fauna/" + name + ".import",
                    '[remap]\nimporter="wav"\ntype="AudioStreamWAV"\npath=' + json.dumps(mapped) + '\n\0')
                if name != missing:
                    archive.writestr("assets/" + target.removeprefix("res://"), header + bytes(64))
        memory.seek(0)
        self.addCleanup(memory.close)
        archive = ZipFile(memory)
        self.addCleanup(archive.close)
        return archive

    def test_nine_manifest_names_do_not_accept_a_missing_compiled_sound(self):
        with self.assertRaisesRegex(ValueError, "Missing or ambiguous"):
            fauna_audio(self.archive(missing="hoof_hard_2.wav"))

    def test_exported_null_terminated_remaps_resolve_all_real_members(self):
        rows = fauna_audio(self.archive())
        self.assertEqual(len(rows), 9)
        self.assertEqual(len({row["member"] for row in rows}), 9)
        self.assertTrue(all(row["bytes"] == 68 and len(row["sha256"]) == 64 for row in rows))

    def test_another_sample_or_outside_path_cannot_satisfy_this_import(self):
        for target in ("res://.godot/imported/bleat_1.wav-" + "a" * 32 + ".sample",
                       "res://../unrelated.sample", "https://example.invalid/sound.sample"):
            with self.subTest(target=target), self.assertRaisesRegex(ValueError, "destination"):
                fauna_audio(self.archive(wrong_target=target))

    def test_zeroed_compiled_resources_are_not_accepted_by_file_length(self):
        with self.assertRaisesRegex(ValueError, "Corrupt or empty"):
            fauna_audio(self.archive(header=bytes(4)))

    def test_valid_wav_resource_cannot_claim_to_be_an_instrument_texture(self):
        with self.assertRaisesRegex(ValueError, "runtime type"):
            imported_asset(self.archive(), "assets/audio/fauna/bleat_0.wav", "texture",
                           "CompressedTexture2D", "ctex", (b"GST2",))

    def test_instruments_require_the_shipped_manifest_and_real_target(self):
        with self.assertRaisesRegex(ValueError, "Invalid packaged asset manifest"):
            cabin_instruments(self.archive())


if __name__ == "__main__":
    unittest.main()
