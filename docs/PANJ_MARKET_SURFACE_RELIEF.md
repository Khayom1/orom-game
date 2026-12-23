# Panj market: native surface detail

Use the maker's existing authored heightfield for the full market atlas, at its
original 2048×2048 resolution. It supplies independent tangent-space relief for
paver grout, wood grain, clay overlaps, woven fabric and produce. The texture is
encoded losslessly; the original colour atlas and roughness texture are unchanged.

- Baseline near asset had seven bufferViews; all original view offsets and every
  original binary byte are preserved. The sole addition is the normal texture
  and its material binding (scale 0.63, matching the market authoring pipeline).
- The close market retains 37,527 triangles, one mesh surface and original
  positions/UVs. The far model is byte-identical. Collision and LOD scripts
  are unchanged.
- Source GLB grows from 2,342,772 to 3,991,840 bytes. The 2K normal is only
  resident in the existing near model; actual GPU compression, frame cost,
  visual quality and Galaxy A35 thermal/FPS performance remain unmeasured.
- Native Godot 4.8 isolated, real source import: 99/99 existing bazaar checks,
  36 capsule sweeps, 52 permanent shapes. New native test verifies 2048×2048
  normal, scale, 215,072 tangent floats, original triangle count and no normal
  on the far model. No screenshot or Android gameplay claim.

Reproduce on the pre-upgrade near GLB with
`python tools/chashmasor_bazaar/upgrade_normal.py assets/bazaar/bazaar_near.glb`.
The generator employs the existing project-owned appearance.py height recipe,
not guessed luminance bump or an external asset. See the legacy market QA for
the previous geometry and original authoring credits.

The same two isolated tests also passed on SHA512-verified official Godot
4.6.3, the existing Android CI engine (99/99 collision checks; full 2048²
normal, 37,527 triangles, 215,048 tangent floats, far material unaffected).
