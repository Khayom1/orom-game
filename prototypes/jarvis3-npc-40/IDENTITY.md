# Offline face-shape controls and duplicate checks

The manual F01M01 pilot has 42 local facial controls in `tools/face01.json`.
All other generated coefficients are **design trials**, not actor models or a
claim of likeness. No photo, name, skin tone, sex, ethnicity or assumed family
relationship feeds the compiler. The 40-household roster fixes fictional IDs
and age-band ranges. The same neutral hm08 geometry is deliberately used for
every trial, not as the final age-specific body or skin.

## Reproduce

Use Python 3.10+ (stdlib only for these checks), from the prototype root. Supply
the unmodified [MakeHuman data directory](https://github.com/makehumancommunity/makehuman/tree/a8bc2d54ff0ac92e78ff71431b1023eda42bf482/makehuman/data)
locally: `3dobjs/base.obj` and `targets/`. Those data files declare
[CC0](https://github.com/makehumancommunity/makehuman/blob/a8bc2d54ff0ac92e78ff71431b1023eda42bf482/LICENSE.ASSETS.md).
No MakeHuman code, installer or network call is needed by these checks.

```sh
export OROM_HM08=/path/to/makehuman/data
python3 tools/identity_morphs.py "$OROM_HM08"
python3 -m unittest discover -s tools -p test_identity.py -v
# Optional: one candidate for authoring, never an automatic release.
python3 tools/identity_morphs.py "$OROM_HM08" --actor F01M01
```

The exact base, target inventory and roster are pinned by digest. The pilot
stays fixed. Other candidates are trialled in bounded batches, narrower age
ranges first. A placed trial must keep the face patch's triangle areas within
0.45–2.25× and normal dots ≥0.70 relative to the neutral template. This is not
a self-intersection, eyelid, rig, final age fit or expression test. Refit all
attached features and retest poses whenever the sculpt changes.

The geometry check measures the 1,653 pairwise distances between 58 corresponding
points from six facial regions, divided by their RMS length. A pair differing by
less than 0.014 RMS is flagged for review. This is an **art-direction heuristic**,
not a biometric threshold, realism score or proof that two faces look different.
It ignores lighting, color, wardrobe, translation, rotation, reflection and uniform
scale. The optional CC0 test writes temporary geometry-only GLBs: one recolored
duplicate and one differently shaped patch. They are deleted after the test.
Without `OROM_HM08` the six synthetic tests run and the CC0 test is skipped.

## Check real exports

Use the full-resolution rest mesh with a `Face Neck Hands` material and a mesh
node named after the fictional slot. For each GLB, the trusted exporter provides
its zero-based, pre-seam hm08 source-vertex stream, one entry per exported skin
vertex. Create the small sidecar only from the **same** export. Do not hand-edit
the mapping. A changed mesh, optimization, material or other byte change requires
regeneration and review of the binding.

```sh
python3 tools/face_check.py bind A.glb A_source.json > A.face.json
python3 tools/face_check.py bind B.glb B_source.json > B.face.json
python3 tools/face_check.py compare A.glb B.glb
# Require the entire roster, not just a sample:
python3 tools/face_check.py compare --all exports/*.glb
```

Bindings check the file hash, selected indices and slot; their semantic mapping
depends on the trusted exporter. The check evaluates mesh-local float positions
and static glTF morph weights (node overrides mesh), not animation, skeletal
deformation, hidden poses or LOD equivalence. It needs a self-contained GLB and
the adjacent `character_audit.py`. Exit 1 indicates flags, insufficient pairs
or incomplete `--all` coverage; exit 2 indicates invalid input. Inspect one
GLB per actor, not multiple outfits under multiple IDs. Inspect all accepted
pairs in-game at gameplay and close-up distances; do not credit this test as
visual approval, total delivery, integration, FPS or device validation.

