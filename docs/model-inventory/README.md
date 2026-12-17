# OROM | model census, old visual baselines, mobile triage

**Result: 6 of 159 planned fictional identities have verified model files in the pinned delivery, 153 do not, and zero have verified evidence strictly above 80/100.** F01 is 4/4 modeled, not accepted at the new quality gate; F02 is 2/4. The other 38 households have no actor model in the two pinned lanes. None of the six is placed in the maintained game source. A near/far pair is one person, not two. A legacy NPC that reuses a Rocketbox skin is not a new family identity.

This audit uses maintained game commit `18be1d6d94d3acd9e60cd90cd4e31ce1369f38b0` (tree `2d63e97e0fbdc92693c10c9e8910d12a3cf3bafe`) and detached family commit `bbaa9aefd02f1d68080d73a7483f38a6a4e35458` (tree `53e7c26c2cc5b1582a74cd00292f251454dd5e78`). Nobody modified the source game or the release package; these results do not score or approve any newer candidate.

## Humans

| Fictional roster category | Planned | Verified LOD pairs | Not delivered in these pins |
|---|---:|---:|---:|
| Adults | 71 | 2 | 69 |
| Elders | 13 | 1 | 12 |
| Adolescents | 30 | 1 | 29 |
| Children | 45 | 2 | 43 |
| **All** | **159** | **6** | **153** |

All six actor ZIPs match the detached release manifest; each of 12 LOD file hashes and lengths also matches, and geometry, skin and animation records parse. Each LOD has a 24-joint skin and two clips in this package. F01 near files total 9,514,820 bytes; its world LODs total 2,519,356 bytes. All six: **15,277,316 near → 4,066,004 world**, a 73.4% raw per-LOD-set reduction; this is not an APK reduction or a guarantee of memory savings.

| Person | Package editorial | Extra independent old witness named in package | Near/world raw bytes | Priority defect in current evidence |
|---|---:|---:|---:|---|
| F01M01 | 76 | 73 | 2,523,636 / 666,048 | Groom/temple strands and sideburn tonality |
| F01M02 | 75 | — | 2,125,704 / 523,724 | Crown strand breakup and natural near transitions |
| F01M03 | 72 | 72 | 2,263,212 / 622,584 | Coarse fringe, muted skin, lips and eye/eyelid response |
| F01M04 | 72 | 70 | 2,602,268 / 707,000 | Hair card and brow-edge visibility; restrained eye reflections |
| F02M03 | 75 | — | 2,632,036 / 738,376 | Stylized scalp and gaze; preserve aged proportions |
| F02M04 | 72 | — | 3,130,460 / 808,272 | Uniform crown; biggest near embedded texture pile (1,730,473 raw) |

These are subjective exact-package baselines, not resemblance percentages or physical-device results. One witness does include detached Cycles frames; others use detached native Mobile software rendering. Do not average an isolated good shot with a weak side/interior/stride and call the result above 80. First work: independently score the four F01 subjects in matched close front/¾/profile and walking views, with normal lighting/views from the actual game. Only accept F01 as a *quality-complete* family when all four clear the gate and the integration/technical checks pass; then finish F02 and scale household by household. Do not reuse one person's face as all 159.

## What exists in the maintained game

- **Legacy people:** 24 distinct authored NPC profile IDs (6 beach, 6 inland, 12 Bogiston/Chashmasor), not a promise they are all onscreen simultaneously. They reuse six licensed full-body meshes; the seventh is the player. Their generated files are not Git blobs in this commit; the checked-in Android recipe fetches/builds them. In a separate retained proof with three input file hashes matching this source, all seven exact manifest GLBs plus first-person arms have existing Godot import remaps and nonempty matching `.scn` cache files. Arms are one filtered subset, no extra identity. This is proof of native asset import in the retained project, not an inspection of the current signed APK.
- **Civic places:** six active semantic locations backed by 12 committed GLBs. All six sites are tied to world scripts. Grocery and pharmacy near scenes use an explicit threaded path from the whitelisted shop identity; no literal-only grep inference. Triangle instances include repeated nodes within the asset, not shadows or scene-wide draw count.
- **Other tracked GLBs:** one goat (9,640 triangle instances, 2 primitives), one rural pickup (42,168, 63), one Sarband 4×4 (57,324, 72). Several environmental/vehicle/animal models are generated or authored directly in GDScript, not additional countable GLB files. Examples: duck, hen, PassWagon, shore, procedural terrain and settlements; 48 retained generated settlement `.res` files are baked draw chunks (3,756,143 bytes), not 48 extra identities. Sparrow is another generated wildlife asset (1,830,400 GLB bytes in the proof; separate 1,763,570-byte texture); not counted among the 15 committed GLB paths. This is why **15 files does not mean 15 models, and nine tracked GLB families is not the total game-model census**.
- **Standalone prototypes:** existing vehicle packs and Astra studio gallery files in the versioned prototype tree are not evidence of placement in the maintained game. Do not substitute them for stock models without separate staging and verification.

| Active civic asset | Near/far raw bytes | Default-scene near/far triangle instances | Original visual baseline admissible here |
|---|---:|---:|---|
| Bazaar | 2,702,028 / 172,848 | 40,662 / 1,206 | No verified numerical score on this exact original pin |
| Hospital | 2,654,900 / 169,520 | 28,330 / 1,064 | Exact committed editorial record: exterior **79**, reception **74**, ward **75**, exam **72** |
| Public reception / «Милитсия» | 2,031,508 / 124,120 | 17,762 / 836 | Earlier standalone packet **73** exterior/**71** room, on *different* near SHA `36b83a1d…`; not assigned to current SHA `c6a6c081…` |
| School | 1,965,748 / 99,140 | 23,711 / 555 | Optimized packet confirms these exact hashes and matched-image deltas, not a numeric art score; the old lower review threshold does not establish >80 |
| Grocery | 981,584 / 103,432 | 10,162 / 482 | No verified numerical score on this exact original pin |
| Pharmacy | 964,240 / 93,908 | 10,080 / 348 | No verified numerical score on this exact original pin |

Sources for the old values: exact git `assets/hospital/README.md`; package `evidence/art-review.json` from the standalone public reception review ZIP; package `evidence/art-review.md` from the School optimized ZIP; exact detached family score JSON and README. An original screenshot, attractive new candidate, engineering pass, unchanged quality during packing, or 80/100 exactly is not a strict >80 approval.

## Mobile optimization priorities

1. **Measure and remove identical animation storage first.** Seven legacy GLBs are **57,484,772 raw bytes** before external textures; **49,205,824 (85.6%)** belong to stored animation buffer views. Byte-for-byte hashing found **10,211,840** duplicate range bytes *within* individual files, and **38,161,412** across plus within all seven. These are duplication bounds, not achieved removal, export savings, or proof of safe sharing between rigs. Same-file compatible accessor/buffer-view reuse is the lowest-risk first experiment; compare all required native channels/poses at the same phases, hands/feet/contact and FPS. Use a common animation library only with per-rig rest pose, proportion and motion invariants, and separately measured export/import effects. Do not remove gameplay clips to meet a size number.
2. **Profile whole-scene texture loads separately from GLBs.** The seven generated human GLBs resolve **48 distinct external image paths, 36,210,400 raw bytes**. Retained environment maps include lighting HDR 6,259,734 bytes, ground normal 5,896,469, panorama 8K 4,226,655 and ground color 3,227,557. First identify active variants and VRAM/upload costs at actual cameras. Keep lettering, eyes/brows, alpha hair, skin detail and roughness readable; use mip-aware compression, UV sharing or smaller *distant* variants when a paired capture supports it. Decoded/mip memory and APK data need separate instrumentation.
3. **Check draw structure, not mesh bytes alone.** Near Sarband and pickup have 72/63 mesh primitives, near school 33 scene primitive instances vs only 25 unique. First test material grouping/shown-node coverage and protect portal/door/wheel motion and collision. Bazaar near is already one primitive (40,662 triangles); blindly merging the whole town is not the remedy. Focus on far proxies, streamed interior bounds, shadow visibility, transparent layers, and scene-wide draw instrumentation near actual routes. A previous retained *software-rendered* native market route has 117 draw calls / 575,695 primitives on the hero framing and 438 / 516,700 on the phone view; different passes are separate baselines, not phone timing.
4. **Install hold gates before scaling.** Per exact near/far hash collect independent >80 close, motion and far/distance rubric evidence, actual native scene placement and enter/exit/collision/LOD tests. Compare A/B on matched camera, daylight, renderer, resolution and route. Record raw and compressed export bytes, resource residency, cold streaming and frame-time percentiles separately; distinguish native software Vulkan from physical Android. Then move to recurring rural environments/props/fauna/vehicles, mapping each semantic asset key to its non-visible variants. Procedural world contents are not marked complete by this audit.

## Reproduce

From the root of the repository with both exact commits available in the local Git history:

```sh
python3 -B tools/model_inventory/audit_inventory.py --game . --family . > inventory.json
```

To reproduce the hydrated fields too, add `--hydrated /path/to/exact-imported-project` with a native Godot project prepared at the pinned source. The family pin can instead come from a second clone given by `--family`.

Without `--hydrated`, the deterministic receipt reads only the exact Git trees and marks the import-size observations omitted. The hydrated directory is a retained, matching-*relevant-inputs* import, not an assertion that every file in it equals the maintained tree. The CLI measures raw files/unique buffer ranges/default-scene instances, not visible draws from triangles, glTF conformance in full, playable family rollout, full export contents, or performance on a phone. The tests include corrupt GLBs, exact replay across both Python modes, absence of a false import claim, and rejection of a wrong repository pin.
