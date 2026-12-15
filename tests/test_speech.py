import hashlib
import json
import struct
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
AUDIO = ROOT / "assets/audio"
VOICE = AUDIO / "voices/tg"
LINES = json.loads((ROOT / "assets/dialogue/tg.json").read_text())["topics"]
MANIFEST = json.loads((AUDIO / "speech.json").read_text())


class Speech(unittest.TestCase):
    def test_text_and_audio_match_manifest(self):
        expected = {}
        for topic, lines in LINES.items():
            for line in lines:
                for register in ("high", "low"):
                    if topic == "player" and register == "high":
                        continue
                    if line.get("actor") == ("daler" if register == "high" else "farzona"):
                        continue
                    key = f"{register}/{line['id']}.ogg"
                    self.assertNotIn(key, expected)
                    data = (VOICE / key).read_bytes()
                    expected[key] = {"sha256": hashlib.sha256(data).hexdigest(),
                                     "text_sha256": hashlib.sha256(line["text"].encode()).hexdigest()}
                    self.assertTrue(data.startswith(b"OggS"))
                    self.assertIn(b"CC BY-NC 4.0", data)
                    self.assertIn(b"\x01vorbis", data)
                    final = data.rindex(b"OggS")
                    seconds = struct.unpack_from("<q", data, final + 6)[0] / 16000.0
                    self.assertGreater(seconds, 0.55, key)
                    self.assertLess(seconds, 9.0, key)
        self.assertEqual(expected, MANIFEST["clips"])
        self.assertEqual(set(expected), {p.relative_to(VOICE).as_posix() for p in VOICE.rglob("*.ogg")})

    def test_license_and_revision(self):
        self.assertIn("/by-nc/4.0/", MANIFEST["license"])
        self.assertIn(MANIFEST["revision"], (ROOT / "THIRD_PARTY_NOTICES.md").read_text())
        self.assertFalse(list(VOICE.rglob("*.safetensors")))
