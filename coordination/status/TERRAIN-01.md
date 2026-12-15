# TERRAIN-01 — OROM Terrain

**State: COMPLETED — scoped implementation and local verification; ready for lead review and integration with the documented shared dependency.** This is not whole-game, commercial, AAA, integrated Android or physical-device acceptance. No next assignment is active.

UTC: 2026-12-15 16:20:00 UTC. Initial claim: 2026-12-15 13:36:16 UTC.
Branch: `parallel/orom-terrain-quality`. Draft PR: https://github.com/Khayom1/orom-game/pull/3
Baseline: `1cefb799ad4b6519b02ead0aded31d546c5cdf31`.
Frozen product: `4c35cce813c30798ce52deed14fee8e61f04ab94`, tree `77017cbc06afc46a53108420c0e1999291428934`.
Final tested HEAD: `a9b5a576f14f9c2978086064e32009dbfa7c7ecf`, tree `3b6c1df0d5fad68f7de31c6d64a40d5e5c3851fb`; strict runner code was committed at `d26103bc0be0b12b465e2f8a9057012575d090a1`. This final documentation-only publication changes no tested product/QA/runner bytes. The immutable final PR end notice records its own commit/tree.

## Actual implementation

Only three shader files alter product behaviour: slope-aware rock projection and correctly oriented normal maps, coherent upper-coast/rural scale and colour, the last18m north-exit gravel transition, and true exterior-wall projection. Internal LOD skirts retain top-normal lighting. C4 defers hidden-fragment normal/projection work until after unchanged coverage discard and avoids unused flat-surface basis work; derivatives remain above divergence. No geometry, collision, anchors, world content, texture resolution or draw submission was reduced or changed.

C3 full9 source16/candidate views pass58 checks; all18 original PNGs were opened by Terrain and lead. The original protected shore pair is byte-identical. C4/C3 four-view equivalence passes33 checks with four byte-identical PNG pairs. Real-input rendered movement passes6 checks over30.077667m, with98native frames and a silent79.911s VFR movie retaining native timing. Thirteen selected original frames were opened; no every-frame/continuous playback or listening claim.

## Final local acceptance

| Gate | Actual final result |
|---|---|
| Original native scope |9/9;161 assertions; original bounds/assertions unchanged|
| Additional two-way actual walk |6/6;300.250678m; maximum support error0.02374763m; maximum step0.04708074m|
| Bridge/seam support in walk |696/696 bridge contacts;409+409 seam observations;0unsupported|
| Original rendered observers |5/5;40 assertions; all17original PNGs opened|
| Protected original coast pixels |128rim+1270coast samples; exact0/255 maximum delta|
| Exact source16 shader travel control |10/10;227.093481s of240s;1547.544257m; exact C4 finally-restoration|
| Final C4 original travel |10/10;234.278385s of240s;1547.539852m; all3bridges; safe driver exit|
| Final C4 walk timing |97.791806s of180s; clean exit/source/engine proof|

The C4 trip keeps tyre-contact ratio0.9993793061, maximum road deviation0.83029175m and peak resident/physics cells150/14. Its single native wall duration is7.184904s/+3.16385% longer than the sequential source16 control, with only5.721615s left to the bound. This narrow margin is explicit; native fixed simulation is not a render benchmark and does not establish shader causality. Keep the original bound during combined integration. No optional repeat or relaxed limit selected a faster PASS.

All13 final-window invocations launched sequentially within the assigned window and original bounds, all exits0, source unchanged/restored. Last Godot terminal: **16:14:06.560949UTC**; operator terminal: **16:14:06.711859UTC**. No local engine remained. Actual release was posted immediately in TERRAIN-LEAD-028 / PR2comment7741574018. No further engine/import/profile run or hidden continuation is planned in this completed scope.

## Cost evidence and its limits

Official Godot4.6.3, Mobile/Vulkan llvmpipe,1280×720, Balanced0.85, adaptive/cap/VSync off. Four ABBA blocks per scenario,24warmup+60actual post_draw intervals/block;120intervals/material/scenario,960total. No outliers removed. Full raw samples, settings, scene/input hashes, UTC, child CPU/RSS and peer-window records are durable.

| Scenario | source16 p50 / p95 / p99 ms | C4 p50 / p95 / p99 ms |
|---|---:|---:|
| Natural village fog |143.127 /283.265 /450.741|123.7055 /172.653 /199.164|
| Same village, fog-disabled diagnostic |148.1785 /263.368 /317.970|137.688 /258.524 /278.073|
| Seam |186.0915 /295.188 /355.674|120.1635 /183.412 /207.320|
| North road |278.076 /609.603 /822.206|180.3165 /324.695 /493.283|

Within each A/B, fog141draws/416393primitives, seam60/215453 and road66/193921 stay identical. Reported video/texture/buffer memory is unchanged; static memory is not claimed identical. Largest descendant peakRSS is2,104,796KiB for fog and1,825,828KiB for seam/road, not summed simultaneous memory. The baseline1901.948ms fog maximum and block drift remain in raw data. Prior C2/C3 mixed tails remain retained and are not pooled with different frozen scene geometry. Coordinated peer releases do not prove absent unrelated host load. No universal causal speedup or physical A35/thermal/battery/sustained30FPS claim.

## Durable evidence, provenance and honest failures

[OROM-TERRAIN-01-final-evidence.zip](https://chatgpt.com/library?file_id=libfile_b99153ba6d3c8191b803a35bbd07afd5&account_id=bedc8365-da9d-43be-8bce-3927852174b6) — **125,746,779bytes /423entries**, SHA256 `de96e1442d3ec4c65415d6b168789b840a9ef294e08fcc54856fee891cadf73d`. ZIP CRC, all listed payload hashes and embedded metadata bytes verified; Library identity/version metadata set and read back. Complete scoped source/QA, final raw native/render/profile results, original PNGs, accepted movie, failed attempts, recovery, legal manifests and standalone current README are included. The packet's a9b5 repository documents are historical checkpoint snapshots; its final README/reports and this final GitHub handoff supersede their old pending notes.

All98untouched native motion frames are separately durable: [OROM-TERRAIN-01-motion-originals.zip](https://chatgpt.com/library?file_id=libfile_92e2af5bb78081919e99c9d1973d01c0&account_id=bedc8365-da9d-43be-8bce-3927852174b6),109,905,537bytes,SHA256 `fe1403ceb65fc757ae91165374723ba894b3f52c468a409b217ff9cb3f40438f`. The complete Git/cache/asset tree was not copied into storage. Earlier first-render/C3/C4 checkpoints remain intact.

C1 native success, two real C3 travel240s timeouts, mixed C2/C3 tails, first protected-coast failure, the rejected first movie, and the incomplete emergency_ro profile all remain separate evidence. No old failure became PASS. Same-session writable recovery matched1014runtime/source/asset/import inputs, checked official engine/Mesa and Git integrity, and retained the read-only original. No remount, replacement session or paid resource. The cause of earlier travel timing remains unestablished.

All117original QA files match source16 exactly. Shared tracked game/assets/tests/workflows/config/notices remain unchanged. Existing legally recorded Poly Haven CC0 maps and OROM field/ridge atlas only; no new product asset. Local generated sparrow differs from original prepared manifest, but is identical within each A/B; lead must use its pinned original asset bytes. Full qualification and hashes are in the report and packet.

## Integration dependency / remaining quality

The shared rural provenance check actually exits1 against the deliberately unchanged source16 manifest. The accepted lead-owned proposal adds coast shader/newinclude to `tools/rural_assets.py` SOURCES and regenerates `assets/rural/manifest.json` from the actual combined tree. Do not paste a stale manifest. Full combined original native/render/Android/soak/signature/ABI and physical A35 validation remain with lead. No helper merge or APK was made; every helper commit carries[skip ci]. At the 15:55 UTC preparation read no helper Actions run existed; final exact Actions state is recorded in the closing PR notice.

Visible residuals: smooth sparse/faceted reachable hills, bright wet highlights, pale fog-bank sheets, fine vertical roadside traces and abrupt outer vertical geometry. The original bank observer toggles existing scenery, not new scenery authored here. No larger connected world, natural apron, AAA or commercial completion is claimed. TERRAIN-02/apron remain unassigned.

ACK LEAD-TERRAIN-001 through009 and LR-001 through026. Latest read: LIVE03f27dd4a7db058ffd836f105217ff44e88c3b2b; messagesc4e0b6f01b1dd138af7f9bf8bfdf68868f3921f8; registrye823ea6eb83931c8731b4eaaec5143c060f70453; README0a1f3a9dd6d820283ea73b7265d27dc78ec7c8f8. LR025 unfinished LR010/foundation-first accounting retained. **LR026: no immediate owner action is needed.** Next concrete action is lead review, dependency refresh and combined acceptance; no new task or autonomous work outside this session is implied.
