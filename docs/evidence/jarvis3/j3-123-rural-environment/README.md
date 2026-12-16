# LR-123 A1 · Навдараи озмоишӣ: rural hamlet fixture

A native Godot 4.6.3 terrain and two-court assembly in fictional local
metres. It is neither an actual settlement placement nor a replacement
for Orom's world, a house interior, an integration approval, or an AAA
parity claim.

## Deliverable

- Two indexed grade tiles of approximately 68 × 67.2 m reuse an identical
  seam of positions, normals and tint. One opaque vertex-color material
  per tile establishes the lane, shoulder, woodland-edge earth, upland
  rocks and level graded courts without texture budgets. Elevation and
  palette are original fictional source, not a survey.
- A 4.50 m crowned lane, transitions at ±3.00 m shoulder edges and a
  retained ±4.10 m right-of-way. Grading eases into steeper land **after**
  the retained strip. Two bounded approaches reach level pads, where
  inherited exterior/farm assets retain their original scale. Closed façades
  and gates are descriptive, not passable doors, gameplay locks or services.
- Nine exact inherited rock near/far pairs. An opt-in local observer
  call switches far→near below 25 m or near→far above 31 m, holding
  the current LOD between those thresholds. No per-frame polling and
  no LOD-triggered collision mutation.
- Optional collision defaults off. Explicit fixture opt-in makes two
  terrain soups and two closed visual-shell boxes. Props, doors, gates
  and rocks never acquire automated colliders. Camera, preview lighting
  and shadows can be disabled separately. At most one orthogonal
  directional shadow map, 1,024 px; no point lights, volumetrics or glow.

One Godot unit is one metre, y up; the fixture expects a unit-scale rigid
parent. The host supplies unique fictional fixture IDs. Invalid IDs stop
before building, and the identity/proxy options are read once on entry.
The local-query interface returns a band and analytic height only. The
LOD interface neither enrolls actors nor places or authorizes a real road.
Stock and J2 content stay untouched.

## Dependencies and replay

Three exact original upstream producers: [J3-008 house](https://github.com/Khayom1/orom-game/tree/96363f5bb3a42b1a391ff7ba8963b80f9cf0a1c9/),
[J3-009 farm](https://github.com/Khayom1/orom-game/tree/49467c88521b615ac4962aab99617cf44980a193/)
and [J3-011 rocks](https://github.com/Khayom1/orom-game/tree/d1853e2b58ac9f336a852b2a7d45ee6627e4f6d6/).
The dependency manifest pins all 12 original glTF payloads, original-work
provenance, license notes and exact commits/trees/blobs. No meshes are
recreated, vendored or downloaded during replay. Prior adobe, timber and
flat-roof cues are inherited from the separately documented J3-008 field
reference; no photographs, survey geometry or third-party textures were
copied. #90 is read-only lineage, not a placement target.

Supply a local read-only Git database containing those three producers
and the [official Godot 4.6.3 Linux desktop release](https://github.com/godotengine/godot-builds/releases/tag/4.6.3-stable).
The helper checks executable SHA-256
f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3,
all source bytes and the exact build version.

```sh
export PYTHONDONTWRITEBYTECODE=1
d=docs/evidence/jarvis3/j3-123-rural-environment
python -IB "$d/replay.py" --producer-git "$EXACT_LOCAL_GIT" --engine "$GODOT463" | cmp "$d/receipt.json" -
python -IOB "$d/replay.py" --producer-git "$EXACT_LOCAL_GIT" --engine "$GODOT463" | cmp "$d/receipt.json" -
```

The optional project-staging argument preserves a *new*, independent
Godot project directory with pinned dependencies and no imported cache.
Open it separately, not under a user profile or stock checkout. The
optional render-staging argument instead writes exact initial scene data
plus dependencies to another new directory for render_blender.py.
Neither can overwrite an existing directory.

## Evidence

| Target-engine check | Verified result |
|---|---:|
| Isolated Godot 4.6.3 controls | 352 passed |
| Shared terrain seam | 75 identical positions, normals and colors; 0 m delta |
| Centerline / lane crossfall / shoulder crossfall / approach grade | 6.338% / 1.9% / 4.4% / 7.856% on fixture probes |
| Opted-in native support rays | 50 positive; at most 1.374 mm from analytic profile |
| Conservative house ROW margin | 6.1656 m |
| Actual transformed mesh vertex margin, both rock LODs | 2.1418 m |
| Default / opted-in collision bodies | 0 / 4 |
| Initial visible mesh surfaces / triangles | 23 / 14,742 incl. 12,432 terrain triangles |

An initial check found slope encroaching at the retained outer strip. After
the correction the largest measured height difference across a 2 mm
material/ROW boundary probe was 0.161 mm. Both instance roots, invalid-ID
refusal, inherited import, collision gating, LOD hysteresis and the shadow
budget were tested. The margin and rays are fixture bounds, not a world or
vehicle safety assertion. Mesh counts are not measured draw calls or FPS.

[Survey preview](preview-survey.jpg), [courtyard preview](preview-yard.jpg):
software Blender 4.3.2 Cycles CPU renders using the exact emitted Godot
terrain arrays, initial placement transforms and inherited glTF meshes.
Camera, background, highlights and exposure are illustrative. No Godot GPU
framebuffer, integrated world, A35, gameplay, CI, APK or release is claimed.
