# Optional source-model close-stem shadow projection

This is *shadow-only* work reduction, not lower quality visible geometry.
Actual near anatomy and branch/leaf rendering stay unchanged. Each promoted
stem still uses precisely the real source detailed mesh. The shadow resource
retains its first 1,204 exact source bark triangles and projects the canopy
from original source geometry/texture onto three depth slices (six triangles).
Source: Rico Cilliers, Poly Haven Tree Small 02, CC0, see README.md.
The source tree is locally adapted, not a scan of Tajik poplar/willow.

The bake uses actual textured triangle coverage, original UV alpha, 3x
supersampling and 16 azimuths × three local sun elevations (16/24/32 degrees).
A lossless L8 3,072×1,728 atlas contains all mip levels. Per-species scissor
cutoffs are calibrated to match projected coverage. Four atlas resources
total approximately 1.61 MB compressed on disk; first use loads the mask for
that stem species. Max two detailed stems (6m/7.5m hysteresis) remains.
The projection is only used for the authored 17:00 sun direction, supported
local solar elevation 12–36°, and normal single-shadow-light arrangement.
Otherwise the full original high geometry casts shadows. Civic and shelter
stems whose authored near shadows are disabled stay exactly unchanged.
Medium/far shadows are unmodified; no collision changes, no resolution change.

Native Godot 4.6.3 Compatibility fixture (software GL), 1280×720, two poses
per species including tilted/non-uniform-scale orientation. True detailed
shadow versus depth projection. Visible triangle counts identical in every
pair. Approximate silhouette overlap and integrated light-deficit coverage
are measured against no-shadow reference. A projected canopy is an
approximation and does not exactly reproduce every tiny leaf shadow.

| Stem | Visible tris | Full→proxy shadow primitives | Silhouette IoU (two poses) | Coverage ratio |
|---|---:|---:|---:|---:|
| Poplar | 39,199 | 78,402→2,434 | .731/.799 | .923/.976 |
| Willow | 43,580 | 130,742→3,644 | .790/.788 | 1.000/.961 |
| Orchard | 41,762 | 167,048→4,848 | .789/.759 | .854/.880 |
| West orchard | 41,762 | 125,288→3,644 | .828/.805 | .980/.963 |

Reproducible native actual packed-resource fixture:
TREE39_OUT=/tmp/tree39-proof TREE39_SHADOW_NAME=fruit godot --path . --rendering-method gl_compatibility --script res://qa/tree39_shadow_packed_native.gd
(use a real display; create output directory first). Runtime QA:
godot --headless --path . --script res://qa/yozgand_source_shadow_proxy.gd
53/53 includes actual shadow-only child, packed masks, fallback, both poses,
full source shadow restoration outside supported lighting, retained high
geometry, and close slot lifecycle.

Bake source tools: compile tools/foliage_photo/raster_source_shadow.cpp
with C++17. It reads the source geometry binary (uint32 vertex count then
14 float channels per triangle-expanded vertex, in the shared anatomical
build representation) and 2048×2048 raw level-0 source atlas alpha; emits
two-channel projected coverage raw and JSON center/radius. Combine masks
using max(channel0,channel1), store grayscale PNG, then use the provided
qa/tree39_pack_shadow.gd to retain real bark geometry and lossless mask
mip chain. Intermediate raw source triangle arrays and masks are not shipped.
No APK or physical Galaxy A35 FPS measured by this implementation.
