# OROM J3-005: weather sky samples

Clear, overcast and dusk gradients with separately masked cloud opacity. Only horizontal wrap is intentional; do not vertically tile the gradients.

Exact base: public OROM #90, b4b69a392ca76e466fcdce5cdce02d6bed38a5a1 / tree c22088d6472efbd1a9651ac522fd330dc6aa524b. Only this package's two new directories are used. All outputs are procedural original work made for OROM, with no imported art, credentials or external files. Individual file SHA-256 and size are in MANIFEST.json.

## Reproduce

From this branch's checkout (Python 3.12, standard library only):

    python3 docs/evidence/jarvis3/j3-005-weather-sky-samples/generate.py 5 assets/jarvis3/j3-005-weather-sky-samples
    PYTHONDONTWRITEBYTECODE=1 python3 docs/evidence/jarvis3/j3-005-weather-sky-samples/verify.py assets/jarvis3/j3-005-weather-sky-samples

The generator takes an explicitly selected package number; use 5 on this branch. For engine verification use a separate default Godot project, copy only this package under its existing relative path, put import_check.gd at the scratch root, and use these two commands. Do not open stock OROM for this test.

    godot --headless --path /path/to/disposable/project --editor --import
    godot --headless --path /path/to/disposable/project --script res://import_check.gd

## Evidence and limits

- Generated payload: 26,381 bytes, excluding manifest, generator and tests.
- Validator passed format/limits and byte-for-byte replay, with three rejection tests (corrupted content, truncated resource, unexpected extra file).
- Isolated Godot 4.8 headless import/load: 3 native preview ShaderMaterials and 6 128x128 Texture2D resources.
- Named near/far GLB mesh nodes are displayed separately in the asset gallery; a consumer must select and implement switching. No collision, gameplay activation, automatic placement or runtime LOD switching is included.
- Visual rendering, project-integrated behavior, GPU profiling, Godot 4.6.3 and physical Galaxy A35 were not tested. No independent human/agent review is claimed.
