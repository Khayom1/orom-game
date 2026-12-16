# LR-101 · Nursery flat · optional near shading-normal repair

Use this only as the near companion to the unchanged
`nursery_far.glb` in the exact
[LR-073 utility fork / PR #82](https://github.com/Khayom1/orom-game/commit/2f0d20e7989f784fe4de96360f6ca62eda44be57).
It is an original optional exterior garden prop, not a new nursery form,
a new material atlas, or approved world placement. Do not load the original
and corrected near variants together.

![Same-camera Blender studio and normal-facing comparison](normal-comparison.png)

## Defect and limited repair

The original smooth near mesh averages opposing incident normals around
thin closed seedling tufts. Across **151 foliage triangles, 194 corner
normals** face behind their own rendered triangle (worst face dot
**−0.5596**). These corners are all above the tray and soil geometry.
Blender preserves all 194 deviations on import. They are not intentional
backfaces, repeated texture samples, or missing UV data. The original
opaque vertex-color material is single-sided and carries no normal texture.
The far GLB has no backward corner beyond the numerical tolerance.

The variant splits only those corners; their normals rotate just enough toward
their own geometric hemisphere to reach dot +0.22, keeping the original
tangent direction. All **4,404** triangle positions, winding and RGBA
corner colors are exact and all **4,210** unaffected normals remain unchanged.
One draw primitive and **1,468 near / 276 far** triangles remain.
Near vertex count grows 1,487 → 1,681 and GLB size 51,544 → 56,988 B
(**+5,444 B**). The unchanged far is 21,564 B. This is an explicit source
tradeoff, not memory savings or a frame-rate claim.

## Reproduce and integrate

Python 3.10+, NumPy and Pillow. Use a private flat export of the exact
source files named by the accepted LR-084 lock, including its manifest.
The stock path is `assets/rural/reference_pack_lr053/lr073/utility` in that
export; the asset root is `assets/rural/reference_pack_lr053`.

```sh
python3 -I -B verify_nursery_normals.py --stock "$stock" --asset-root "$asset_root" --legacy-lock "$lr084_lock"
# Optional generate the two source outputs in a fresh directory:
python3 -I -B verify_nursery_normals.py --stock "$stock" --asset-root "$asset_root" --legacy-lock "$lr084_lock" --emit /tmp/orom-nursery-source
blender -b -t 2 --factory-startup --disable-autoexec --python-exit-code 42 --python render_normal_parity.py -- "$stock" "$PWD/nursery-near-normals-v2.glb" /tmp/orom-nursery-blender
python3 -I -B summarize_blender_proof.py --renders /tmp/orom-nursery-blender --output-dir /tmp/orom-nursery-proof
```

88 independently pinned audit inputs include 62 LR-071–073 GLBs,
the common LR-071 atlas and the LR-074 materials. The three real
textured near GLBs use the expected sampler, UV channel and material
cells with at least 1.499 texels of border clearance; no degenerate or
mixed-cell UV triangles were found. The rest deliberately use vertex
colors. LR-074's 24 external repeat maps are held separate; none of their
normal maps is silently assigned to this nursery. LR-075 gallery images
are evidence, not supposed material inputs.

The [source receipt](normal-repair-evidence.json) records six rejected
regressions, including stock normals, changed geometry or color and
masking a face error by marking the material double-sided. The
[Blender receipt](blender-render-evidence.json) records exact same-camera
alpha masks, 194 → 0 reversed imported corners, and 100 → 0 diagnostic
pixels. Red exists only in the proof shader, not in the GLB. Color renders
use the original PBR material; GPU or software differences may change
pixels. No device, placement, lighting integration, LOD transition or
runtime acceptance is claimed. Return to the separately approved world
baseline or omit this optional prop if native shading/LOD fails.

Original rural art and this normal-only derivative follow the inherited
[CC0 1.0 dedication](https://github.com/Khayom1/orom-game/blob/2f0d20e7989f784fe4de96360f6ca62eda44be57/assets/rural/LICENSE.txt).
Proof scripts retain the project code license. No new textures,
fonts, signs, scenes, workflow files, or APK.
