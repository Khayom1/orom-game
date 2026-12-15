# TERRAIN-01 — final scoped handoff

**COMPLETED**, 2026-12-15 16:20:00 UTC. Local scoped verification is complete; ready for lead review/integration with the shared provenance dependency. Whole-game art/commercial/device acceptance is not complete. No new assignment is active.

## Exact sources and branch

- Baseline: `1cefb799ad4b6519b02ead0aded31d546c5cdf31`.
- Frozen C4 product: `4c35cce813c30798ce52deed14fee8e61f04ab94`; tree `77017cbc06afc46a53108420c0e1999291428934`.
- Final tested full HEAD: `a9b5a576f14f9c2978086064e32009dbfa7c7ecf`; tree `3b6c1df0d5fad68f7de31c6d64a40d5e5c3851fb`. Render/native runner version: `d26103bc0be0b12b465e2f8a9057012575d090a1`.
- Branch `parallel/orom-terrain-quality`, Draft [PR3](https://github.com/Khayom1/orom-game/pull/3), base `feature/orom-sarband`. Final publication changes only this handoff/status/report/proposal; exact final documentation commit/tree is in the immutable closing PR3 and PR2 notices. No tested runtime or QA changed after verification.

Only `shaders/rural_terrain.gdshader`, `shaders/terrain.gdshader` and `shaders/terrain_quality_projection.gdshaderinc` change product behaviour. SHA256 respectively:

```text
66f940835ec4206afd3e409addef2aa92a717e203ea2baae702165aa3db8c224
25ba9057e59e8e72c7d5704e64dfe2ff4a15bc90883dfea2abd7f58a6caa9635
fdcd2a8fd42392b3debd55866a46c6c88df09dd9f233efecea6777ff85dfeec9
```

The rest of the18changed paths are owned QA/reference fixtures, runners and coordination/docs; the exact list is in `terrain-quality-final-ownership.json` and the Git diff. All117original QA files are byte-identical to source16. Shared tracked game/assets/tests/workflows/project/export/notices remain unchanged.

## What changed and why

Coherent slope-aware material projection and normal orientation replace stretched rock sampling; upper-coast/rural scale and colour match, the final18m north-exit gravel join is softened, and real outer-wall texture projection is corrected. Internal LOD skirt lighting retains top normals, avoiding the early candidate's dark cell bands. C4 skips exact-zero samples, defers hidden-fragment work after unchanged HLOD coverage discard, and avoids unused flat-surface bases while computing derivatives before divergence. No geometry/physics/anchor/content/texture-resolution/draw reduction.

## Accepted local results

| Evidence | Result and raw location in final packet |
|---|---|
| Final original native9 |161/161; `build/terrain-quality-native-c4/receipt.json` plus one-gate receipts/logs/fresh original JSONs|
| Final extra walk6 |300.250678m; max support error0.02374763m; max step0.04708074m;696/696bridgecontacts;409+409seam observations/0unsupported;97.791806s of180|
| Exactsource16 shader travel control |10/10;1547.544257m;227.093481s of240; `build/terrain-quality-native-source16-control/`; finally-restoration proof separate|
| Final C4 vehicle travel |10/10;1547.539852m;234.278385s of240;3bridges; tyre contact0.9993793061; road deviation0.83029175m; safe exit|
| Original rendered observers5 |40/40; all17original PNGs opened; `build/terrain-quality-observers-final-summary.json`;1398protected coast samples at0/255delta|
| Source16/C3 visual comparison |9views/58checks;18originals directly opened by Terrain and lead; protected shore pair byte-identical|
| C3/C4 visual equivalence |4views/33checks; four byte-identical PNG pairs|
| Actual live motion |30.077667m/6checks;98native frames; silent79.911s VFR movie preserving native timing;13selected originals opened|
| C4 cost |Four scenarios/960raw intervals, complete source/resource-bound ABBA reports and summaries; see status/report for the table|

The single C4 native trip took7.184904s/+3.16385% longer than its sequential source16 control and had only5.721615s remaining to the original bound. This remains a narrow margin. It is not a render/FPS benchmark or proof of shader causality. `terrain-quality-travel-comparison.json` retains this observation and both earlier C3timeouts. Do not increase the bound or repeat selectively to erase those failures.

All final-window jobs ended normally; last Godot16:14:06.560949UTC, operator16:14:06.711859UTC, no active local engine. Immediate release: PR2comment7741574018 / TERRAIN-LEAD-028. LEAD008/009 windows and actual peer releases are retained. No host-wide exclusivity claim; no more local engine/profile/import run is planned.

## Durable artifacts

- [OROM-TERRAIN-01-final-evidence.zip](https://chatgpt.com/library?file_id=libfile_b99153ba6d3c8191b803a35bbd07afd5&account_id=bedc8365-da9d-43be-8bce-3927852174b6): **125,746,779bytes /423entries**, SHA256 `de96e1442d3ec4c65415d6b168789b840a9ef294e08fcc54856fee891cadf73d`. CRC/payload hashes verified. Complete current README, source/QA, logs/reports, original stills, accepted movie, failed attempts, recovery and license/provenance. Bundled repo docs are a9b5historical snapshots; the packet's final README and reports supersede their old pending notes.
- [OROM-TERRAIN-01-motion-originals.zip](https://chatgpt.com/library?file_id=libfile_92e2af5bb78081919e99c9d1973d01c0&account_id=bedc8365-da9d-43be-8bce-3927852174b6): all98untouched PNGs;109,905,537bytes; SHA256 `fe1403ceb65fc757ae91165374723ba894b3f52c468a409b217ff9cb3f40438f`.
- [OROM-TERRAIN-01-walk.mp4](https://chatgpt.com/library?file_id=libfile_00a283441ff081918ece974761e2be88&account_id=bedc8365-da9d-43be-8bce-3927852174b6):18,773,683bytes; SHA256 `4b22a5782b9928aff1ecb0901ca04d0a4966b657a02f54336395058b8c9fb9ed`. Accepted movie is also included at the final packet root; rejected first encoding is separately labelled under attempts.
- [OROM-TERRAIN-01-C4-cost-and-guards.zip](https://chatgpt.com/library?file_id=libfile_1081f9b4e8b88191a0a22901b0e1a5a9&account_id=bedc8365-da9d-43be-8bce-3927852174b6): smaller11,111,986byte cost/guard checkpoint; SHA256 `59ffd06b48006158f68ad03a44cdec8f81cd162d6bc486e30d1d4ca0bf325a90`.

Original per-image hashes are in the reports/review records and `MANIFEST.json`; engine, renderer, scale/cap, cameras/weather/readiness, source/assets and raw intervals are retained. Official4.6.3 executable SHA256 `f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3`; Mesa library `0004262f4dc95585492d55925face67a79a7c869ad8760b42ae01bd0bdb807a2`.

## Integration instructions and remaining limits

1. Review the three-file product diff against pinned source16. Use original prepared assets for the combined tree. Local re-exported sparrow differs from the source16 prepared manifest; every A/B here used identical local bytes, but this is not full source16 release-asset equivalence.
2. Apply the small source-list patch in `coordination/proposals/TERRAIN-01.md`: add coast shader/newinclude to the shared rural generator dependencies, regenerate the manifest from the actual combined sources, run its original `--check`. Its actual unchanged helper-side check exits1; this is a known integration dependency, not a full pipeline PASS.
3. Review/cherry-pick or squash within lead ownership, preserving other contributors. Publish a new combined integration commit without the helper skip marker and run full original native/render/Android/soak/signature/ABI acceptance. Keep240s travel/other bounds unchanged. Do not merge this helper branch into main automatically.
4. Validate real A35 performance/thermals and final combined appearance. The software-renderer table and native fixed simulation do not prove30FPS on the owner device. No immediate owner test is needed to complete this handoff.

Scoped reproduction in a separately prepared exact checkout, with no competing engines and a coordinated window:

```bash
python3 tools/terrain_quality_verify.py --engine "$OROM_GODOT" --output build/terrain-quality-native-review
python3 tools/terrain_quality_render.py observers --tag=review
python3 tools/terrain_quality_render.py pairs --reference-c3 --views=seam,north-road,village-fog,exterior-diagnostic --tag=review-equivalence
python3 tools/terrain_quality_render.py profile --views=village-fog --fog-comparison --tag=review-fog
python3 tools/terrain_quality_render.py profile --views=seam,north-road --tag=review-seam-road
```

These are reproduction commands, not instructions to duplicate optional work. The final foreground window operator is included as evidence; its dated time window is not a reusable scheduler. The original full gates remain lead-owned. To roll back product behaviour, revert the three shader changes and regenerate shared provenance from the actual resulting combined tree; preserve other contributors and evidence, never force-reset shared branches.

Remaining art: broad smooth/sparse/faceted reachable hills, bright wet highlights/pale fog sheets, fine vertical roadside traces and abrupt outer geometry. The original rural-bank observer toggles existing scenery and is not new work claimed here. TERRAIN-02/natural apron are unassigned. LR025's full LR010/world expansion/AAA aspiration remains unfinished; the material patch does not lower or satisfy that entire expectation. C1/C3 failures, mixed tails and actual ext4 emergency_ro recovery are fully retained with their limits. Existing legal maps only; no new license burden or product asset, and no broader commercial/audio-license clearance claim.

ACK LR-001–026 / LEAD-TERRAIN-001–009. **No immediate owner action is needed.** Source/evidence are frozen and recoverable; planned session end will be announced in own DraftPR and to lead with exact final publication SHA/tree. No hidden continuous activity, new session, new task or spending is implied.
