import hashlib
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import sys
import unittest
from unittest.mock import MagicMock, patch

ROOT = Path(__file__).resolve().parents[3]
REPO = Path(os.getenv("OROM_AUDIT_REPO", str(ROOT))).resolve()
FONT = Path(os.getenv("OROM_FIXTURE_FONT", "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"))
SCRIPT = ROOT / "tools/jarvis4/j4-012-tajik-ui-coverage/audit.py"
SNAPSHOT = ROOT / "docs/evidence/jarvis4/j4-012-tajik-ui-coverage/baseline.json"
SPEC = importlib.util.spec_from_file_location("audit", SCRIPT)
AUDIT = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(AUDIT)

COUNTS = {
    "game/main.gd": 6,
    "game/phone.gd": 44,
    "game/phone_map.gd": 2,
    "game/phone_store.gd": 3,
    "game/interaction.gd": 8,
    "game/touch_controls.gd": 1,
    "game/lan_session.gd": 36,
    "game/performance_meter.gd": 1,
    "game/device_benchmark.gd": 39,
    "game/world_save.gd": 4,
    "game/vehicle_directory.gd": 15,
    "game/product_world.gd": 15,
    "game/shared_objects.gd": 13,
    "game/climate.gd": 7,
    "game/bird.gd": 8,
    "game/npc.gd": 1,
    "game/rural_life.gd": 17,
}


class Tests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.static_report = AUDIT.report(REPO, None)

    def test_exact_source_scope(self):
        result = self.static_report
        self.assertEqual(tuple(AUDIT.FILES), tuple(COUNTS))
        self.assertEqual(
            {row["path"]: row["candidate_count"] for row in result["sources"]},
            COUNTS,
        )
        self.assertEqual(len(result["candidates"]), 220)
        self.assertTrue(all(row["nfc"] for row in result["candidates"]))
        self.assertNotIn("game/settings_panel.gd", AUDIT.FILES)
        self.assertNotIn("game/phone_ui.gd", AUDIT.FILES)
        self.assertIsNone(result["missing_glyphs_in_selected_font"])
        self.assertIsNone(result["selected_font_sha256"])

    def test_new_surface_anchors(self):
        anchors = (
            ("game/vehicle_directory.gd", 75, "Мошинҳо"),
            ("game/product_world.gd", 279, "Аз %s иҷозат пурсед. Харита › Мошинҳо"),
            ("game/shared_objects.gd", 96, "Тасдиқи мизбонро интизор шавед."),
            ("game/climate.gd", 56, "Борон"),
            ("game/climate.gd", 56, "Борони шадид"),
            ("game/bird.gd", 100, "Мушоҳида"),
            ("game/npc.gd", 66, "Суҳбат"),
            ("game/rural_life.gd", 474, "Соати хизмат: "),
        )
        rows = {(r["path"], r["line"], r["text"]) for r in self.static_report["candidates"]}
        for anchor in anchors:
            with self.subTest(anchor=anchor):
                self.assertIn(anchor, rows)

    def test_comments_and_unicode(self):
        rows = AUDIT.extract(
            "x", '# "Салом"\n"Ғӯ" # "Хато"\n"И\u0304"\n"s"'
        )
        self.assertEqual([x["line"] for x in rows], [2, 3])
        self.assertEqual([x["nfc"] for x in rows], [True, False])

    def test_glossary_preserves_flags_and_links_new_source(self):
        terms = self.static_report["terminology"]
        self.assertEqual({key for key, value in terms.items() if value["review"]},
                         {"connection", "solo"})
        shared = [
            ref["line"] for ref in terms["connection"]["forms"]["пайваст қатъ шуд"]
            if ref["path"] == "game/shared_objects.gd"
        ]
        self.assertEqual(shared, [144, 285])

    def test_review_only_for_two_forms(self):
        rows = AUDIT.extract("x", '"Бозии танҳо"\n"Танҳо бозӣ"\n"танзимотӣ"')
        terms = AUDIT.terminology(rows)
        self.assertTrue(terms["solo"]["review"])
        self.assertEqual(terms["settings"]["forms"], {})

    def test_known_font(self):
        result = AUDIT.report(REPO, FONT)
        self.assertEqual(result["missing_glyphs_in_selected_font"], [])
        self.assertEqual(result["selected_font_sha256"], hashlib.sha256(FONT.read_bytes()).hexdigest())

    def test_font_checks_unobserved_tajik_and_observed_cyrillic(self):
        observed = set().union(*(AUDIT.chars(r["text"]) for r in self.static_report["candidates"]))
        self.assertIn("Б", observed)
        self.assertNotIn("Ӣ", observed)
        supported = (observed | set(AUDIT.LETTERS)) - {"Б", "Ӣ"}
        mock_font = MagicMock()
        mock_font.__enter__.return_value.getBestCmap.return_value = {
            ord(c): c for c in supported
        }
        with patch("fontTools.ttLib.TTFont", return_value=mock_font):
            self.assertEqual(AUDIT.report(REPO, FONT)["missing_glyphs_in_selected_font"],
                             sorted({"Б", "Ӣ"}))

    def test_cli_fixture_replays_byte_for_byte_with_pinned_font(self):
        fixture = SNAPSHOT.read_bytes()
        if hashlib.sha256(FONT.read_bytes()).hexdigest() != json.loads(fixture)["selected_font_sha256"]:
            self.skipTest("Supplied font differs from the committed fixture font.")
        stdout = subprocess.check_output(
            [sys.executable, "-B", str(SCRIPT), "--repo", str(REPO), "--font", str(FONT)]
        )
        self.assertEqual(stdout, fixture)


if __name__ == "__main__":
    unittest.main()
