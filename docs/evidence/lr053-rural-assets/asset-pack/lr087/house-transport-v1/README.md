# LR-097 · Lossless transport for indexed courtyard GLBs

**Optional offline packaging only.** These ZIPs repair a transport-size
regression: when the approved indexed GLBs were fed directly to DEFLATE,
they got larger than the original meshes under the same ZIP policy. An
offline filter now reduces those bytes and restores every approved GLB
**byte for byte before Blender or the game reads it**. There are no
new GLB variants, glTF extensions, draw primitives, reorders, shaders,
engine dependencies, or changes to the existing collision contracts.

| Complete level-6 transport | Stock indexed v1, six GLBs | Corrected entry v2, nine GLBs |
| --- | ---: | ---: |
| Ordinary ZIP of unindexed originals | 47,038 B | 50,075 B |
| Ordinary ZIP of approved indexed selection | 76,256 B | 71,741 B |
| Ordinary solid ZIP of approved selection | 72,902 B | 68,888 B |
| **Filtered ZIP of approved selection** | **22,776 B** | **23,691 B** |
| Restored GLBs, uncompressed and byte-exact | 458,796 B | 494,172 B |

Complete ZIP sizes include the manifest, local headers and directory.
These two archives are separate alternatives, not one scene. They save
70.13% / 66.98% against ordinary ZIP of the approved sets, and 51.58% /
52.69% against ordinary ZIP of the unindexed sets. The filtered ZIP also
beats both ordinary and solid comparators at levels 1, 3, 6 and 9.
The same filter applied to unindexed data produces a still-smaller archive
(19,994 B / 21,536 B at level 6), but it would **not** restore the approved
indexed files. This is not a claim that indexing itself compresses better.

`transport.py` is a separate developer tool, 24,820 B raw or 8,855 B of
level-6 raw DEFLATE before any decoder-member header. If delivered for
the first time, count it too; sending the Python file uncompressed can
offset the saving. Encoding and decoding add an offline prep step.
**Do not ship the ZIP or decoder with the game.** The ordinary approved
GLBs remain the fallback when the preparation step is not available.

## Bindings and handoff

* **Stock v1:** only the six exact files from
  [5483668e](https://github.com/Khayom1/orom-game/tree/5483668ead48cec9de0b35c5ce4fc8fbe9b8b5ab/docs/evidence/lr053-rural-assets/asset-pack/lr087/houses-index-v1).
  Use its own selector, collision documents and stock entrance holds.
* **Entry v2:** three exact corrected indexed nears from
  [e8ee2e0](https://github.com/Khayom1/orom-game/tree/e8ee2e0b7fb434e1c4730cf6cfd53fee12e949ea/docs/evidence/lr053-rural-assets/asset-pack/lr087/houses-entry-index-v2),
  three unmodified stock fars from
  [ec2a1e2](https://github.com/Khayom1/orom-game/tree/ec2a1e2b011cda50d00bdc0f45e03d72f521f2c3/docs/evidence/lr053-rural-assets/asset-pack/lr087/houses),
  and the three exact shared ramp meshes from
  [f737c298](https://github.com/Khayom1/orom-game/tree/f737c298592d4a77d4ff2b44c18de1a3699f26aa/docs/evidence/lr053-rural-assets/asset-pack/lr087/houses-threshold-v1).
  Preserve the original far, pinned LOD selection, thresholds/hulls and
  separately reviewed collision/entrance instructions. This excludes v3.
* The archive includes GLBs only as reversible streams, plus their hashes
  and provenance. It does not bundle or authorize placement, the source
  inventory, dynamic doors, ramp hulls, overhead records or source
  selectors. Keep those authoritative documents from the pinned kits.
  Never mix an output from one archive into the other selection.

The transform stores exact GLB header and JSON bytes, palettes each
float32 position axis and normal word without quantization, and predicts
native little-endian uint16 indices from their existing first-appearance
order. Colors stay literal. Ordinary DEFLATE compresses those reversible
streams in a standard two-member ZIP. The offline wrapper understands
only the pinned layouts. It reconstructs exact original buffer bytes,
padding and metadata, verifies SHA-256 and Git blob IDs before writing
a new destination, and verifies output readback.

## Replay

Python 3.10+ standard library. No network, branch, or game commands:

```sh
python3 -I -B transport.py restore stock-index-v1 --archive stock-index-v1.zip --output /tmp/orom-stock-new
python3 -I -B transport.py restore entry-index-v2 --archive entry-index-v2.zip --output /tmp/orom-entry-new
```

With the complete exact sibling source directories, measurement and
optional desktop import replay:

```sh
ROOT=/path/to/exact/lr087
TH=/path/to/exact/houses-threshold-v1
python3 -I -B transport.py check --root "$ROOT" --threshold-root "$TH" --archives "$PWD"
python3 -I -B transport.py pack stock-index-v1 --root "$ROOT" --threshold-root "$TH" --output /tmp/orom-stock-copy.zip
python3 -I -B layout_probe.py --root "$ROOT" --threshold-root "$TH"
# For Blender, restore into two absent dirs at $STAGE/stock-index-v1 and $STAGE/entry-index-v2:
blender --background --factory-startup --disable-autoexec --threads 1 --python-exit-code 1 --python blender_readback.py -- "$ROOT" "$TH" "$PWD" "$STAGE"
```

The [CPU receipt](evidence.json) reports 17 refusals per set, four levels,
independent and solid comparisons, and exact archive readback. On zlib
1.4, repeated level-6 packing is byte-identical; other versions may
produce different ZIP bytes but must restore identical GLBs.
[Blender 4.3.2](blender-evidence.json) imported 30 source/restored files
with identical mesh and color arrays, materials, triangles, normals and
transforms. No game loading, GPU traffic, package installation, FPS or
Galaxy A35 result was measured.

[Direct-layout experiment](direct-layout-evidence.json): 9,765 trials
across 21 view layouts and 31 vertex orders on six stock indexed and three
corrected indexed nears. The best tested raw-size-nonincreasing level-6
arrangements still used 68,733 / 50,911 B in per-file raw DEFLATE, versus
45,597 / 33,598 B for unindexed sources. They are **not shipped**; the
offline transport preserves the exact approved binaries and incurs no
new engine-side work. Original art retains the [stock CC0 dedication](https://github.com/Khayom1/orom-game/blob/ec2a1e2b011cda50d00bdc0f45e03d72f521f2c3/docs/evidence/lr053-rural-assets/asset-pack/lr087/houses/LICENSE.txt)
and the [threshold CC0 dedication](https://github.com/Khayom1/orom-game/blob/f737c298592d4a77d4ff2b44c18de1a3699f26aa/docs/evidence/lr053-rural-assets/asset-pack/lr087/houses-threshold-v1/LICENSE.txt).
