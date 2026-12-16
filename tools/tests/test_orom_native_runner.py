"""Source-only tests; the engine is a fixture and the lease is private."""
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import textwrap
import time
import unittest

TOOLS = Path(__file__).resolve().parents[1]
VERSION = "4.6.3.stable.official.7d41c59c4"


class NativeRunnerTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.repo, self.out = self.root/"repo", self.root/"runs"
        self.repo.mkdir()
        self.git("init")
        self.git("config", "user.email", "fixture@example.invalid")
        self.git("config", "user.name", "Test Fixture")
        self.git("remote", "add", "origin", "https://github.com/Khayom1/orom-game.git")
        self.put("project.godot", "project fixture")
        self.put("qa/check.gd", "git blob")
        self.head = self.commit()
        self.bootstrap = self.root/"bootstrap.py"
        self.bootstrap.write_text(f"import sys\nfrom pathlib import Path\nsys.path.insert(0, {str(TOOLS)!r})\n"
            f"from orom_native_runner import main\nraise SystemExit(main(gate=Path({str(self.root/'lease')!r})))\n")
        self.ok = self.fake("okay")

    def git(self, *argv):
        return subprocess.check_output(["git", "-C", str(self.repo), *argv],
                                       text=True, stderr=subprocess.DEVNULL).strip()

    def put(self, name, text):
        p = self.repo/name
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(text)
        return p

    def commit(self):
        self.git("add", "-A")
        self.git("commit", "-m", "Fixture source")
        return self.git("rev-parse", "HEAD")

    def fake(self, name, initial="", version=VERSION):
        p = self.root/name
        p.write_text("#!/usr/bin/env python3\nimport os,pathlib,subprocess,sys,time\n"+textwrap.dedent(initial)+f"""
kind = sys.argv[1:]
if "--version" in kind:
    print({version!r}, flush=True)
elif "--import" in kind:
    assert "FIXTURE_TOKEN" not in os.environ
    for k in ("HOME","XDG_RUNTIME_DIR","XDG_CONFIG_HOME","XDG_DATA_HOME"):
        assert pathlib.Path(os.environ[k]).is_dir()
    assert "--headless" in kind and "Dummy" in kind
    pathlib.Path(".godot").mkdir()
elif "--smoke-test" in kind:
    assert pathlib.Path("build/.gdignore").is_file()
    pathlib.Path("build/gameplay.json").write_text('{{"passed":true}}')
else:
    assert pathlib.Path(".godot").is_dir()
    assert pathlib.Path("qa/check.gd").read_text() == "git blob"
""")
        p.chmod(0o700)
        return p

    def start(self, *flags, engine=None, worktree=None, head=None, timeout=8):
        args = [sys.executable, "-B", str(self.bootstrap), "--worktree", str(worktree or self.repo),
                "--head", head or self.head, "--artifacts", str(self.out), "--timeout", str(timeout),
                "--godot", str(engine or self.ok), *flags]
        proc = subprocess.Popen(args, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
                                env={**os.environ, "FIXTURE_TOKEN":"not inherited"})
        self.addCleanup(self.dispose, proc)
        return proc

    @staticmethod
    def dispose(proc):
        if proc.poll() is None:
            proc.kill()
        proc.communicate(timeout=10)

    def finish(self, proc, ok=True, contains=None, timeout=10):
        output, error = proc.communicate(timeout=timeout)
        self.assertEqual(proc.returncode == 0, ok, (output, error))
        if contains:
            self.assertIn(contains, error)

    def place(self, proc):
        line = proc.stdout.readline()
        self.assertTrue(line.startswith("Artifacts: "), line)
        return Path(line.split(": ", 1)[1].strip())

    def receipts(self):
        return [json.loads(p.read_text()) for p in self.out.glob("*/*/receipt.json")]

    @staticmethod
    def await_value(fn, timeout=6):
        stop = time.monotonic()+timeout
        while time.monotonic()<stop:
            value = fn()
            if value:
                return value
            time.sleep(.025)
        raise AssertionError("Fixture wait expired")

    def test_exact_snapshot_no_dirty_bytes_and_linked_worktree_profiles(self):
        twin = self.root/"linked"
        self.git("worktree", "add", "--detach", str(twin), self.head)
        self.put("qa/check.gd", "changed")
        self.put("local-secret", "do not stage")
        first = self.start("--qa", "qa/check.gd")
        second = self.start("--qa", "qa/check.gd", worktree=twin)
        self.finish(first)
        self.finish(second)
        self.assertFalse((self.repo/".godot").exists())
        self.assertFalse((twin/".godot").exists())
        receipts = list(self.out.glob("*/*/receipt.json"))
        self.assertEqual(len(receipts),2)
        self.assertNotEqual(receipts[0].parent.parent,receipts[1].parent.parent)
        for receipt in receipts:
            self.assertFalse((receipt.parent/"project/local-secret").exists())
            self.assertEqual(json.loads(receipt.read_text())["head"],self.head)

    def test_bad_head_origin_version(self):
        self.finish(self.start("--version-only",head="a"*40),False,"HEAD does not match")
        self.finish(self.start("--import-only",engine=self.fake("old",version="4.6.2")),False,"Expected Godot")
        self.assertFalse(list(self.out.glob("*/*/logs/import.log")))
        self.git("remote","set-url","origin","https://example.invalid/Khayom1/orom-game")
        self.finish(self.start("--smoke"),False,"canonical")

    def test_symlink_source_and_uncommitted_qa(self):
        self.finish(self.start("--qa","qa/absent.gd"),False,"absent")
        (self.repo/"not-an-asset").symlink_to("/etc")
        self.finish(self.start("--version-only",head=self.commit()),False,"Unsafe committed object")
        self.assertFalse(list(self.out.glob("*/*/logs/version.log")))

    def test_export_attributes_cannot_omit_source(self):
        (self.repo/".git/info/attributes").write_text("qa/check.gd export-ignore\n")
        self.finish(self.start("--version-only"),False,"omitted committed source")

    def test_two_native_calls_serialize_without_blocking_staging(self):
        hold = self.fake("hold","""
            if "--version" in sys.argv:
                pathlib.Path(os.environ["XDG_DATA_HOME"], "held").touch()
                time.sleep(2.3)
        """)
        first = self.start("--version-only",engine=hold)
        place = self.place(first)
        self.await_value((place/"data/held").is_file)
        second = self.start("--version-only",timeout=1)
        other = self.place(second)
        self.finish(second,False,"budget exhausted")
        self.assertTrue((other/"project/project.godot").is_file())
        self.assertFalse((other/"logs/version.log").exists())
        self.finish(first)
        self.finish(self.start("--version-only"))

    @staticmethod
    def dead(pid):
        path = Path(f"/proc/{pid}/stat")
        try:
            return path.read_text().rsplit(")",1)[1].split()[0] in ("Z","X")
        except FileNotFoundError:
            return True

    def lost_controller(self, abort):
        hang = self.fake("hang","""
            if "--version" in sys.argv:
                child = subprocess.Popen(["/bin/sleep","30"])
                print(f"{os.getpid()} {child.pid}",flush=True)
                time.sleep(30)
        """)
        proc = self.start("--version-only",engine=hang,timeout=8 if abort else 2)
        place = self.place(proc)
        native = place/"logs/version.log"
        line = self.await_value(lambda: native.read_text().strip() if native.exists() else "")
        pids = [int(p) for p in line.split()]
        self.assertTrue(all(not self.dead(pid) for pid in pids))
        if abort:
            proc.kill()
        self.finish(proc,False)
        self.await_value(lambda: all(self.dead(pid) for pid in pids))
        self.await_value(lambda: json.loads((place/"receipt.json").read_text())["status"] ==
                         ("cancelled" if abort else "failed"))
        self.finish(self.start("--version-only"))

    def test_controller_sigkill_releases_after_own_group_dies(self):
        self.lost_controller(True)

    def test_timeout_releases_after_own_group_dies(self):
        self.lost_controller(False)

    def asset(self, name="assets/visual/lighting.hdr"):
        cache = self.root/"approved"
        file = cache/name
        file.parent.mkdir(parents=True,exist_ok=True)
        file.write_bytes(b"fixture payload")
        entry = {"path":name,"bytes":file.stat().st_size,"sha256":hashlib.sha256(file.read_bytes()).hexdigest()}
        raw = json.dumps({"version":1,"files":[entry]}).encode()
        manifest = self.root/"asset-list"
        manifest.write_bytes(raw)
        return file,["--assets-from",str(cache),"--asset-manifest",str(manifest),
                     "--asset-sha256",hashlib.sha256(raw).hexdigest()]

    def test_approved_asset_is_separately_receipted(self):
        file, options = self.asset()
        proc = self.start("--import-only",*options)
        place = self.place(proc)
        self.finish(proc)
        info = json.loads((place/"receipt.json").read_text())
        self.assertEqual((info["source_files"],info["asset_files"],info["asset_sha256"]),(2,1,options[-1]))
        self.assertEqual((place/"project/assets/visual/lighting.hdr").read_bytes(),file.read_bytes())

    def test_asset_manifest_hash_content_and_private_path_refusals(self):
        file, options = self.asset()
        self.finish(self.start("--version-only",*options[:-2]),False,"require --assets-from")
        self.finish(self.start("--version-only",*options[:-1],"0"*64),False,"hash or size")
        file.write_bytes(b"x"*len(file.read_bytes()))
        self.finish(self.start("--version-only",*options),False,"digest mismatch")
        outside = self.root/"outside"
        outside.write_bytes(file.read_bytes())
        file.unlink()
        file.symlink_to(outside)
        self.finish(self.start("--version-only",*options),False,"links")
        for name in ("qa/DONT-ECHO.gd","home/config","assets/rural/baked/generated.res"):
            _, bad = self.asset(name)
            result = self.start("--version-only",*bad)
            _, error = result.communicate(timeout=10)
            self.assertIn("out-of-scope",error)
            self.assertNotIn(name,error)
        self.assertFalse(list(self.out.glob("*/*/logs/version.log")))

    def test_no_overlay_over_tracked_source(self):
        _, options = self.asset()
        self.put("assets/visual/lighting.hdr","source wins")
        proc = self.start("--version-only",*options,head=self.commit())
        self.finish(proc,False,"committed-file replacement")

    def test_main_smoke_requires_a_positive_report(self):
        no_report = self.fake("no-report","""
            if "--smoke-test" in sys.argv:
                raise SystemExit(0)
        """)
        self.finish(self.start("--smoke",engine=no_report),False,"gameplay evidence")
        self.finish(self.start("--smoke"))
        passed = [r for r in self.receipts() if r["status"]=="pass"]
        self.assertEqual(len(passed),1)
        self.assertRegex(passed[0]["gameplay_sha256"],"^[0-9a-f]{64}$")
        self.assertFalse((self.repo/"build").exists())

    def test_zero_exit_error_and_hung_error_both_fail(self):
        for suffix, delay in (("zero",0),("hang",30)):
            engine = self.fake(suffix,f"""
                if "--import" in sys.argv:
                    print(chr(27)+"[31mSCRIPT ERROR: fixture"+chr(27)+"[0m",flush=True)
                    time.sleep({delay})
                    raise SystemExit(0)
            """)
            self.finish(self.start("--import-only",engine=engine),False,"Godot error",timeout=4)
        self.finish(self.start("--version-only"))


if __name__ == "__main__":
    unittest.main()
