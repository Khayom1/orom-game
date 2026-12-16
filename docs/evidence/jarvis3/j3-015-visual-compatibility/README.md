# J3-015 | Visual package compatibility

**Boundary:** seven independent producer branches, not an installation into the game.
Each package is designed to load from the root of its own disposable desktop project.
The lighting and animal scenes use `res://<filename>.gltf` there. Those paths would need
review and remapping before mounting the packages together in a shared project. Asset
counts are source counts, not a draw-call, streaming, memory, FPS or device forecast.

## What was checked

- J3-008 to J3-014 supply **40 runtime files** (32 glTF meshes, 3 materials, 5 scenes),
  525,341 payload bytes, 3,038 source triangles and 33 glTF primitive/material slots.
  Includes both LODs, one copy of each shared part, no textures; excludes manifests,
  code, previews and imported cache sizes. The 512 KiB limit applies per producer,
  not to the total. Other limits are 600 triangles and two material slots per mesh.
- The closed-profile checker independently decodes each embedded binary. It checks
  canonical IDs, SHA-256, size, float layout, winding, unit normals, bounds, opaque
  PBR, color ranges, normalized vegetation weights, LOD reduction, scene resources
  and the original-contribution declaration. It does not import producer Python,
  launch a scene, adjudicate copyright or prove artistic quality. This is not a
  general-purpose glTF or Godot parser; unknown resource constructs are rejected.
- The 4.6.3 receipt is checked against all manifest and payload hashes, target engine
  identity, mesh/scene/surface/triangle counts, vegetation channels, light and part
  counts. It describes **desktop headless** import and instantiation only. Recorded
  measurements are not a cryptographic attestation of execution. Optional 4.8 probe
  logs have a separate version/count check, not the target evidence check.
- The first 4.6.3 probe had a type inference failure that was corrected separately.
  A later pre-LOD-change receipt was rejected as stale. The regenerated complete
  4.6.3 receipt for all seven packages matches the current J3-010 far meshes.
  Preview renders are a separate visual reference, not a target GPU result.

## Replay

Use Python 3.10+, Git and a local repository that already has the baseline and producer
objects. Start in the root of the J3-015 branch. Export only the producer directories
from the seven exact, reviewed commits to a new temporary location. This does not
check out, run or install any producer scripts.

```sh
set -eu
s=j3-015-visual-compatibility
e=docs/evidence/jarvis3/$s
export OROM_PACKAGES="$(mktemp -d)"
export REPO="$(git rev-parse --show-toplevel)"
python -B - "$e/pins.json" <<'PY'
import json, os, pathlib, re, subprocess, sys
pins = json.loads(pathlib.Path(sys.argv[1]).read_text())
for slug, sha in pins.items():
    if not re.fullmatch(r"j3-0(?:0[89]|1[0-4])-[a-z-]+", slug) or not re.fullmatch("[0-9a-f]{40}", sha):
        raise SystemExit("Unexpected slug or commit")
    for folder in ("assets/jarvis3/", "docs/evidence/jarvis3/"):
        paths = subprocess.check_output(["git", "--no-replace-objects", "-C", os.environ["REPO"],
                                        "ls-tree", "-rz", "--name-only", sha, "--", folder+slug+"/"])
        for name in paths.decode().split("\0"):
            if not name:
                continue
            if pathlib.PurePosixPath(name).parent != pathlib.PurePosixPath(folder+slug):
                raise SystemExit("Unexpected source path")
            dest = pathlib.Path(os.environ["OROM_PACKAGES"])/slug/name
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_bytes(subprocess.check_output(["git", "--no-replace-objects", "-C",
                                                      os.environ["REPO"], "cat-file", "blob", sha+":"+name]))
PY
python -B tools/jarvis3/$s/catalog.py "$OROM_PACKAGES" --pins "$e/pins.json" \
  --git-dir "$REPO" --target-receipt "$e/target_receipt.json" > "$OROM_PACKAGES/replay.json"
python -B tests/jarvis3/$s/test_catalog.py
python -BO tests/jarvis3/$s/test_catalog.py
```

The checker emits JSON only on success; rejection returns exit 2 with a reason on stderr.
`--git-dir` requires the full SHA map. It validates each direct baseline parent (or
a single additional linear vegetation correction), additive changed paths, file modes
and Git blob hashes. The prior vegetation revision must have the same bounded file set
relative to baseline. Fetch enough history to include that intermediate object. Without
local Git verification, the CLI labels a supplied mapping `provided_only`; without a
mapping, it reports `unpinned`. Neither fallback proves Git publication. Replays using
the same options and exact files are deterministic.

The 27-test suite covers both the positive path and rejection of stale or forged
metadata, missing files, dependency escapes, tampered geometry and mismatched Git
history. Its working copies and Git fixtures are temporary. No APK, PR, CI dispatch,
production files or saves are involved.
