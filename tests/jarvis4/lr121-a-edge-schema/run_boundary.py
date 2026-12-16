"""Play the schema witness against exact already-available local git objects."""
import argparse
import hashlib
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile


TOUCH = "f6b0717ca54425ebd024bdd59ce90c47f6944717:tools/jarvis4/lr121-a-native-touch/"
PROBE = "16cd6348667a25aecfeb328b765efb511df30a8c:tools/jarvis4/lr121-a-interaction-probe/"
PINNED = {
    TOUCH + "touch_router.gd": "19db74d9aee0ccf43eb726c21d4a6793e3152e9e16763c6e1cc945c762c7b120",
    TOUCH + "native_touch_input.gd": "72ecc44ef2eb3b205fabb6fc9c03f05a55c229b77f7abf66cc8269261c153ddf",
    PROBE + "context_double.gd": "d10b0ead1679cd134d46b49d8c215c85ab074924434bbf32d934a8a5bef7f4c9",
    PROBE + "interaction_probe.gd": "60006a6471777665bebd13e54f81eab3bc6d949fe74eb296e7783e9c529d3742",
}
PROJECT = '''config_version=5
[display]
window/size/viewport_width=390
window/size/viewport_height=780
window/stretch/mode="canvas_items"
[rendering]
renderer/rendering_method="gl_compatibility"
'''


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", type=Path, required=True, help="local git checkout with both exact objects")
    args = parser.parse_args()
    godot = os.environ.get("GODOT", "godot")
    with tempfile.TemporaryDirectory(prefix="orom-j4-edge-schema-") as tmp:
        root = Path(tmp)
        for ref, sha in PINNED.items():
            source = subprocess.check_output(["git", "-C", str(args.repo), "show", ref])
            if hashlib.sha256(source).hexdigest() != sha:
                raise SystemExit(f"Source mismatch for {ref}")
            (root / ref.rsplit("/", 1)[1]).write_bytes(source)
        (root / "project.godot").write_text(PROJECT, encoding="utf-8")
        shutil.copyfile(Path(__file__).with_name("test_boundary.gd"), root / "test_boundary.gd")
        env = dict(os.environ, HOME=tmp, XDG_DATA_HOME=tmp, XDG_CONFIG_HOME=tmp, XDG_CACHE_HOME=tmp)
        run = subprocess.run(
            [godot, "--headless", "--path", tmp, "--script", "res://test_boundary.gd"],
            env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
            encoding="utf-8", check=False, timeout=30,
        )
        print(run.stdout, end="")
        bad = re.search(r"(?im)^\s*(?:script error|error|warning):", run.stdout)
        if run.returncode or bad or "edge-boundary checks=52 failures=0" not in run.stdout.splitlines():
            raise SystemExit("Schema witness did not pass")


if __name__ == "__main__":
    main()
