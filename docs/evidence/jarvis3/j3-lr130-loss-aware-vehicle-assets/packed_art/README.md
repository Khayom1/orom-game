# LR-130 lossless wheel-opening v2 art transport

This read-only producer packages the exact sanitized LR-127/128 public
synthetic yard at commit b6a011458cda6d88faa7b4540b2dc9a8e040f846. Its Git
tree and two original public source blobs are independently pinned. The
master prototype, 24 fictional rows, condition/physics code, and approved
visual v2 geometry remain unchanged. The release scope includes eight
model keys and five independent roles per model: body_near, body_far,
interior_near, wheel_near, wheel_far. The 40 roles are not 40 different
vehicles. No historical data or registry contents are read by this packer.

A GLB contains the same JSON document with only its base64 buffer URI
removed, and the **same decoded buffer bytes** in the BIN chunk. JSON is
canonically reserialized (numbers and semantics preserved), space-padded;
BIN is zero-padded only to GLB alignment. This is container repackaging,
not mesh quantization, Draco, Meshopt, mesh merging or a runtime
decompressor. Material parameters, attributes, typed accessors, index and
primitive order, triangulation, body/tire scale, colors, seat/tub and
wheel-opening metadata remain identical. It rejects unexpected textures,
external data, skin/morph/animation or codec extensions; no partially or
silently dropped data. See [Khronos glTF 2 specification, Binary glTF](https://registry.khronos.org/glTF/specs/2.0/glTF-2.0.html#glb-file-format-specification)
and [Godot 4.6 3D import formats](https://docs.godotengine.org/en/4.6/tutorials/assets_pipeline/importing_3d_scenes/available_formats.html).

## Exact measured sizes

| Like-for-like artifacts | Old | GLB | Difference |
|---|---:|---:|---:|
| 40 mesh source assets, raw | 3,301,444 B | 2,491,820 B | −809,624 B (24.52%) |
| Meshes plus art manifest, raw | 3,352,526 B | 2,548,313 B | −804,213 B (23.99%) |
| 40 meshes, deterministic ZIP DEFLATE-9 | 511,534 B | 464,127 B | −47,407 B (9.27%) |
| Meshes and art manifest, same ZIP | 519,156 B | 473,806 B | −45,350 B (8.74%) |
| 40 serialized Godot imported scenes, on disk (two independent cold imports) | 807,927–807,962 B | 807,948–807,962 B | first −14 B, second +35 B; no meaningful reduction |

ZIP measurement uses identical policy/timestamps on the two mesh inventories.
These are source/pack/cache file byte counts, **not** decoded mesh RSS,
VRAM, load latency, or FPS. Native proof is desktop Linux Godot 4.6.3
headless, not Android/A35 or a gameplay run; the scoped producer makes no
performance claim beyond measured transport bytes.

## New output API

Use the b6a011 project staged with the predecessor's unchanged
integration_public/stage_public.py. Supply a new output path, separate
from the predecessor. Only that new path receives the generated files.

```bash
python -B /path/to/lr127/integration_public/stage_public.py --output /your/scratch/old-yard
python -B repack.py --source /your/scratch/old-yard --output /your/scratch/glb-pack
cmp /your/scratch/glb-pack/generated/manifest.json packed-art-manifest.json
cmp /your/scratch/glb-pack/art-pack-receipt.json art-pack-receipt.json
LR130_APPROVED_TEST_SOURCE=/your/scratch/old-yard python -B -m unittest -v test_repack
LR130_APPROVED_TEST_SOURCE=/your/scratch/old-yard python -O -B -m unittest -v test_repack
```

The generated manifest preserves the old application schema and geometry
revision and adds transport_revision=orom.lr130.glb-lossless/1 plus
source_art_manifest_sha256, source_public_mount_sha256 and
source_public_commit. For each models[model].files[role] entry, path
is precisely res://generated/<model>/<role>.glb with exact packed SHA/size,
and source_sha256/source_bytes preserve the old glTF identity. Other fields
are retained. A consumer must opt into this version and verify its exact
manifest/roles: the old .gltf-only loader is not modified here and cannot
be pointed at this directory without an explicit resolver change.

## Native proof

```bash
python -B native_replay.py --source /your/scratch/old-yard \
  --repo /path/to/archive.git --engine /path/to/Godot_v4.6.3-stable_linux.x86_64 \
  --work /your/scratch/lr130-native
python - native-author-receipt.json /your/scratch/lr130-native/native-author-receipt.json <<'PYCOMPARE'
import json, pathlib, sys
a, b = (json.loads(pathlib.Path(p).read_bytes()) for p in sys.argv[1:])
for result in (a, b):
    result.pop("serialized_godot_import_cache")
if a != b:
    raise SystemExit("native semantic evidence mismatch")
PYCOMPARE
```

Fresh pack generation in normal and optimized Python yielded all 40
GLBs, both manifests and the receipt exactly the same on each build.
Cold Godot editor import plus separate headless fixture then passed 459
checks: scene graph and axis/transforms, native arrays (positions,
normals, vertex colors, indices and formats), surface budgets, bounds and
all stored material values excluding process/path identity. There is
no authored rig/morph/animation in this mesh set. A **test-only** copy
of the predecessor's mesh resolver changed one .gltf suffix to .glb,
then the actual predecessor wheel-well suite passed 90 controls over
2,880 full-travel/steer tire vs exterior/interior/trim/glass poses with
zero crossings. No replacement production runtime is committed by this
lane, and no GPU footprint is inferred from file sizes.

Export only the code and locked manifest/receipts with this README;
do not commit the generated roles, scratch projects or editor caches.
