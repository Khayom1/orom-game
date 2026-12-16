# J3-007: standalone OROM visual asset catalog

LR-112 authorizes inspection of the six J3-001–006 published packages only. The tool and shipped inventory neither install nor alter those assets. The producer baseline is exact #90 (b4b69a392ca76e466fcdce5cdce02d6bed38a5a1); pins.json records exact GitHub branch commits and Git blob IDs for the payloads, manifests, inherited validators and import evidence. Provenance here is the packages' original-procedural-work declaration, not a separate license grant.

## Reproduce

From the J3-007 checkout, with a separate Git clone of OROM containing the six locked commits:

    D=tools/jarvis3/j3-007-asset-catalog-validation
    T=tests/jarvis3/j3-007-asset-catalog-validation
    OROM_GIT=/absolute/path/to/orom-git-clone
    export OROM_PACKAGES="$(mktemp -d)"
    python3 - "$D/pins.json" <<'PY'
    import json, os, pathlib, subprocess, sys
    git = ["git", "-C", os.environ["OROM_GIT"]]
    for p in json.load(open(sys.argv[1])):
        subprocess.run([*git, "cat-file", "-e", p["head"] + "^{commit}"], check=True)
        for path in p["files"]:
            target = pathlib.Path(os.environ["OROM_PACKAGES"]) / p["slug"] / path
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(subprocess.check_output([*git, "show", p["head"] + ":" + path]))
    PY
    python3 "$D/catalog.py" "$OROM_PACKAGES" > inventory-offline.json
    PYTHONDONTWRITEBYTECODE=1 python3 "$T/test_catalog.py"
    PYTHONDONTWRITEBYTECODE=1 python3 -O "$T/test_catalog.py"

Fetch any missing commits by their listed branch before materialization; the command reads the pinned SHA, not the moving branch head. For a new engine run, pass --godot /absolute/path/to/godot to the catalog command. The inherited importer runs in disposable projects, not the stock game. Without the option the inventory marks fresh import not_run and carries the original publication receipt separately. Send stdout to a fresh file; nonzero exit means no valid inventory.

## Interpretation

The catalog verifies exact blobs before using package code and reuses the inherited verifier for format and replay. It separately checks provenance, cross-package canonical IDs, package-local material references, and collects machine-readable records and previous import evidence. Four GLBs have 20 explicitly named meshes; local aliases such as variant_1_near are reused intentionally, but their full resource-plus-fragment IDs are unique. Relative material references are normalized in their package instead of globally; e.g., two preview.gdshader files are different resources. No automatic LOD switching is provided.

Fixture controls include damaged or missing payloads, duplicate JSON and canonical IDs, path identity normalization, a dangling dependency, rewritten hashes, provenance drift, missing import evidence, modified executable source, and symlinks. No rendered or gameplay acceptance, GPU profiling, Godot 4.6.3 run, or Galaxy A35 test is asserted.

## Published run

12 catalog tests passed under Python 3.12 normal and optimized modes. The 21 payload files total 321,616 bytes: four GLBs exposing 20 meshes, five preview materials, ten textures and two shaders. All 15 material links are package-local. All six original validators replayed and each exercised three negative cases. The published inventory contains a fresh Godot 4.8 headless replay for all six pins. Independent offline recomputation matched payload hashes, package-local links and GLB mesh counts; no delegated engineering worker performed the implementation.
