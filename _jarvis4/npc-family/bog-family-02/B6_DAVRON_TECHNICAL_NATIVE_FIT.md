# JARVIS 4 — Canonical Davron 72, detached technical baseline

`bog_family_02_n01` in `bog_family_02`, fictional retired household member. Roster blob `7927b94e5f5e3a55b0f99c9aedcdb1e4e128b0c0`. The unshown technical source is not a finished character, scene, portrait, outfit, walk, real likeness, or human age/health assessment.

Official MPFB v2.0.18 exact bundled source, commit `d0a32e57a7f915cb2f2b95410e2117648c7bbb7e`, CC0-1.0 mesh, modifier, rig and weight data, no embedded application code. Pinned archive SHA256 `ada7c4ff11e79cf6ed9b441bccabc52c9359f2848b988f66e89c14c30b21fed7`. Source scale uses authoring age only on original A8 curve `.5 + (72–25)/(2 × (90–25)) = 56/65`, native source `2b26b6a904742bec12ec45f6f1625e6c443048e6`; source/age proof `efeef788d10b7400d7e7ee6fe7e58da5bce9fbc20914e013476d755345fffa04`. Verified seven applied old morph files and actual weights, real distinct sculpt rather than scaling the prior actors. Relative to a matched-young control with same other authoring values and height, 25.713 mm RMS across 13,380 homologous points, and all 53 rest matrices differ, max joint-origin difference 50.17 mm. Original C8/A36 files were read only after export to verify distinctness; no reuse of their body shapes.

Native portable GLB 933,676 bytes, exact SHA below, 14,517 vertices and 26,756 triangles. Independent exact Godot 4.6.3 re-import and physics check reproduced the author receipt byte-for-byte, SHA256 `d96bad0113c983b6d23a850f163ad733b9a3401bb84169477acdefd4a834ac63`. Actual 371 checked invariants, 118 settled floor ticks over 140, 53 bones, about 0.429 mm raw solver/model height error; ray-height alignment only changes visual model transform. This is a detached fixed pose, not actual gait. Technical stage can now support independent head and wardrobe drafts; do not mount/integrate. **0/40 households accepted.**

```json
{
  "bones": 53,
  "capsule_height_m": 1.76999998092651,
  "capsule_radius_m": 0.300000011920929,
  "failures": [],
  "floor_ticks_post_settle": 118,
  "foot_contact_height_error_m": 0.0000000232248567044735,
  "godot": "4.6.3-stable (official)",
  "godot_executable_sha256": "f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3",
  "input_glb_sha256": "1a70e0c6ffd45f53bce0a3790168d0c6479c3f5c72c8841c899f3b35e2f6e6b2",
  "max_bind_pose_error_m": 0.0000698969815857708,
  "max_visual_floor_offset_m": 0.000428711617132649,
  "max_weight_sum_error": 0.0000458145514130592,
  "mesh_vertices_in_import": 14517,
  "neutral_left_ground_delta_m": -0.0000000157742761075497,
  "neutral_right_ground_delta_m": -0.0000000157742761075497,
  "positive_checks": 371,
  "rig_stature_m": 1.70765316486359,
  "tick_count": 140,
  "uncorrected_error_ticks_over_1_mm": [],
  "uncorrected_max_contact_height_error_m": 0.000428688392275944,
  "wall_detected": true,
  "wall_expected_z_m": 0.899999988079071,
  "wall_stop_z_m": 0.899137496948242,
  "what_tested": "sole floor height at fixed bind pose while detached capsule was dropped and translated until wall; no walk animation or stationary stance claims during translation"
}
```
