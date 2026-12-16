import contextlib
import importlib.util
import io
import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parents[3]
TOOL = ROOT / "tools/jarvis4/j4-017-ui-resource-regression/ui_budget.py"
SPEC = importlib.util.spec_from_file_location("j4_ui_budget", TOOL)
budget = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(budget)

REL = "ui/icons/map.svg"
HTML = '<!DOCTYPE html><main><!-- <p> --><script>"<b>"</script><circle/></main>'
SVG = '<svg xmlns="http://www.w3.org/2000/svg"><title>Map</title><path/></svg>'


class BudgetTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.repo = Path(temporary.name)
        self.git("init", "-q")
        self.git("config", "user.name", "Fixture")
        self.git("config", "user.email", "fixture@example.invalid")
        self.git("config", "core.autocrlf", "false")
        self.write("ui/index.html", HTML)
        self.write(REL, SVG)
        self.write("ui/hud.gd", "# func _process(delta):\nfunc _process(delta):\n\tpass\n")
        self.base = self.commit()
        self.groups = {"fixture": budget.group(
            ("ui/index.html", "ui/hud.gd"), ("ui/icons",),
            {".html", ".svg", ".gd", ".png"}, total_bytes=1200, max_file_bytes=600,
            files=4, html_start_tags=8, svg_elements=6, frame_hook_declarations=2,
        )}

    def git(self, *args):
        return subprocess.check_output(["git", "-C", str(self.repo), *args],
                                       stderr=subprocess.PIPE, text=True).strip()

    def write(self, rel, text):
        path = self.repo / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        if isinstance(text, bytes):
            path.write_bytes(text)
        else:
            path.write_text(text, encoding="utf-8")

    def commit(self):
        self.git("add", "--all")
        self.git("commit", "-q", "--no-gpg-sign", "-m", "Isolated fixture")
        return self.git("rev-parse", "HEAD")

    def cli(self, *extra):
        with mock.patch.dict(budget.PROFILES, {"fixture": (self.base, self.groups)}):
            stdout = io.StringIO()
            with contextlib.redirect_stdout(stdout):
                result = budget.main(["--repo", str(self.repo), "--profile", "fixture", *extra])
        return result, stdout.getvalue(), json.loads(stdout.getvalue())

    def result(self, expected=0):
        status, _, report = self.cli("--candidate", "HEAD")
        self.assertEqual(status, expected, report)
        self.assertEqual(report["runtime"], "NOT_MEASURED")
        return report

    def test_baseline_and_repeated_output_reproduce_without_reading_worktree(self):
        before = self.cli()
        self.write("ui/index.html", "uncommitted " * 1000)
        after = self.cli("--candidate", "HEAD")
        self.assertEqual(before, after)
        code, _, report = before
        self.assertEqual(code, 0)
        group = report["groups"]["fixture"]
        self.assertEqual(group["baseline"], group["candidate"])
        self.assertEqual(group["baseline"]["metrics"], {
            "files": 3, "total_bytes": len(HTML) + len(SVG) + 52,
            "max_file_bytes": max(len(HTML), len(SVG), 52),
            "html_start_tags": 3, "svg_elements": 3, "frame_hook_declarations": 1,
        })
        self.assertTrue(all(value == 0 for value in group["delta"].values()))

    def test_byte_growth_at_boundary_and_tajik_is_counted_in_bytes(self):
        self.write("ui/index.html", HTML + "ӯ" * 128)  # exactly 256 bytes
        self.commit()
        report = self.result()
        self.assertEqual(report["groups"]["fixture"]["delta"]["total_bytes"], 256)
        self.write("ui/index.html", HTML + "ӯ" * 128 + "x")
        self.commit()
        report = self.result(1)
        self.assertEqual([item["code"] for item in report["findings"]], ["PER_FILE_GROWTH"])
        self.assertEqual(report["findings"][0]["actual"], len(HTML) + 257)

    def test_independent_workload_proxies_fail_even_when_bytes_pass(self):
        self.write("ui/index.html", HTML + "<i>" * 6)
        self.write(REL, SVG.replace("</svg>", "<path/>" * 4 + "</svg>"))
        self.write("ui/hud.gd", "func _physics_process(_delta):\n\tpass\n" * 3)
        self.commit()
        findings = self.result(1)["findings"]
        self.assertEqual({item["metric"] for item in findings}, {
            "html_start_tags", "svg_elements", "frame_hook_declarations",
        })

    def test_group_totals_and_file_count_detect_new_resources(self):
        self.write("ui/icons/new-a.png", b"x" * 610)
        self.write("ui/icons/new-b.png", b"x" * 610)
        self.commit()
        findings = self.result(1)["findings"]
        self.assertEqual({item["metric"] for item in findings}, {
            "total_bytes", "files", "max_file_bytes",
        })

    def test_removed_baseline_assets_and_files_fail(self):
        (self.repo / REL).unlink()
        (self.repo / "ui/index.html").unlink()
        self.commit()
        findings = self.result(1)["findings"]
        self.assertEqual({item["code"] for item in findings}, {
            "BASELINE_RESOURCE_MISSING", "REQUIRED_RESOURCE_MISSING",
        })

    def test_nonregular_unsupported_pointer_and_invalid_sources(self):
        self.write(REL, '<!DOCTYPE svg [<!ENTITY t "ignored">]><svg>&t;</svg>')
        self.write("ui/icons/fake.png", b"version https://git-lfs.github.com/spec/v1\n")
        self.write("ui/icons/not-measured.txt", "not a selected resource type")
        self.write("ui/index.html", b"\xff")
        os.symlink("../index.html", self.repo / "ui/icons/link.svg")
        self.commit()
        report = self.result(1)
        self.assertFalse(report["groups"]["fixture"]["candidate"]["complete"])
        codes = {item["path"]: item["code"] for item in report["findings"] if "path" in item}
        self.assertEqual(codes, {
            REL: "UNMEASURED_RESOURCE", "ui/icons/fake.png": "GIT_LFS_POINTER",
            "ui/icons/link.svg": "NON_REGULAR_RESOURCE",
            "ui/icons/not-measured.txt": "UNSUPPORTED_RESOURCE",
            "ui/index.html": "UNMEASURED_RESOURCE",
        })

    def test_missing_revision_is_an_error_not_a_pass(self):
        code, _, report = self.cli("--candidate", "does-not-exist")
        self.assertEqual(code, 2)
        self.assertEqual(report["status"], "ERROR")
        self.assertNotIn("groups", report)

    def test_unrelated_committed_changes_are_outside_scope(self):
        self.write("unrelated/audio.bin", "ignored" * 500)
        self.commit()
        report = self.result()
        self.assertTrue(all(value == 0 for value in report["groups"]["fixture"]["delta"].values()))


if __name__ == "__main__":
    unittest.main()
