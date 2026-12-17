# JARVIS 4 — Boghiston 01: occupied clothing and exact contact regressions

## Mavluda A36: native tests at exact occupied assets

- Baseline R02 `9d926ed8e4102b5dc85fdea4bd0034e8f0161c3fedc74a5eff77897b7da6b4b4`.
- Conservative R03S composite `3f0673ce71072d5b3a523694bfbe5bcfa6f96df9ee99ea3e197ad15aa70c2587`; guarded splice changed only the two exact cardigan binary ranges, POSITION bounds, and consequent asset bytes. All previously assembled face/body, other clothes, rig/binds, animation, and chosen soles stayed byte-for-byte.
- Pinned official Godot 4.6.3 executable SHA256 `f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3`. The independent occupied harness measures only indexed fitted portrait plus indexed technical skin, not clothing or hair. Body-only height after the head split was a real harness false rejection (1.377411246 m vs 1.589061260 m). Actual combined height 1.589061110 m; absolute error 0.000150101 mm at the retained 0.050 mm limit.
- Both artifacts' 821 matching-speed checks and 821 deliberate-mismatch checks behaved as expected. 225 floor ticks each. Each clean test compares the two exact 337-vertex soles embedded in the occupied GLB. At .98 m/s, drift 0.002398346 mm, pass 2 mm gate. At .78 m/s, 60.000539 mm, correctly reject. Both reconstructed JSON result dictionaries are exactly equal apart from the input GLB SHA. No fixed added sole height. No change to actual capsule, floor physics or original gate.
- R02 distinct frozen positive and negative receipts SHA256 `a0d9c00a4e7995e6c780ca6476c90e622ab637ecb6292f4d1a09a7c5d630af30`, `be03b9b56726bf0f11ba7133a8085c10f303732daa2f65a0fc47d2cd1929c8e0`; R03S reruns `4b21d418cc02145bc19b2fe6cb5bc8ca759dd5e488c79b1793467d00333b02ee`, `009ab05293ec4e92096c73edeaf9c9e530a71018c66a4e6561cf17f82d5afc7d`.

## Exact CPU posed garment/skin check, not visual acceptance

77 imported pinned native pose readbacks, 2,772 garment/skin and 308 core layer checks per artifact. Counts here are sums per phase, not cumulative damage or exposed pixels. All non-cardigan contacts reproduce exactly between A/B.

| Measurement | Bind rest R02→R03S | Idle R02→R03S | Walk R02→R03S |
|---|---:|---:|---:|
| Cardigan triangles intersecting body | 0→0 | 1429→192 | 5165→1247 |
| Cardigan/tunic intersecting pairs | 0→0 | 3409→2930 | 11858→10500 |

The conservative standalone cardigan guard did not add bind-rest self-crossings; sampled moving self-pair peaks 234→214 idle, 261→254 walk. These are counts, not proof about each self pair. Aggressive R03 did add bind-rest self-crossings and stays rejected. Conservative R03S still has at least one reported external intersection in all moving samples. Its most severe walk peak changed 98→37 triangles against the body and 230→220 pairs against the tunic. Keep held pending visible depth/normal-material inspection. Full composite results SHA256 `b5e6194aa4f1ada245d006a1c05745f4112d45fc1a32dbff8b2af044dba2261d` and `8f9a9d92df8ad90c87c5f2e1f30beefb7ddb19319ec9a49f4f54236f3b0b376b`.

## Mahina H12: hold localized shirt alternative

Native baseline contact map: upper sleeves/armholes only, approximately |X| 110–140 mm and Y 913–951 mm in author coordinates. No real likeness, head/face motion change, or clinical claim. Candidate moved 255 overshirt verts no more than 5.835 mm; baseline exact `23f6f73166517093df7deca7aef355c3e16743ceb527ddb7c2d217972f66646e` retained. In 76 native poses it improved aggregate shirt/skin counts 1,743→1,271 idle and 5,909→4,580 walk; peaks 101→74 and 113→95. All 18 idle and 57 walk still flag. No new shirt/head or shirt-vs-other-layer pairs, but the weld-aware guard found new nonadjacent shirt self pairs, peak 27 idle and 36 walk, with moving total peak 259→261. Candidate rejected; do not publish as a replacement. Native result SHA256 `4091bf7fefd184340406bd01746b50610d115d3f2a9ecbcaa145d052fb642afe`.

All tests are detached authoring diagnostics. No device acceptance, world/runtime mount, stock edits, merge, APK, release, CI dispatch, or household acceptance. **0/40 complete.**
