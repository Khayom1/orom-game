# OROM: local coast → Bogiston assembly readiness, LR‑022 follow-up

Recorded 2026-12-16 UTC. **Investigation only. No Mobile/Vulkan pixel or ABBA acceptance, Android build, real-device FPS result, or proof of the CI timeout's cause.**

## Provenance

- Baseline: [`167c70527032f05a67f2ba44410a71ac8ea4c4cd`](https://github.com/Khayom1/orom-game/commit/167c70527032f05a67f2ba44410a71ac8ea4c4cd), parent `a5e0f32a0eb00b1bceb69df84348c9b1e31fe880` (frozen worker). All tracked source matched Git before the baseline; setup and ABBA observer identities retained.
- Comparison: the *same* assembled baseline, with only `game/rural_layout.gd` and `assets/rural/manifest.json` from [PR #10](https://github.com/Khayom1/orom-game/pull/10) head [`f4f1f767e415cde1a6f79e48e3cd667a95d38383`](https://github.com/Khayom1/orom-game/commit/f4f1f767e415cde1a6f79e48e3cd667a95d38383). This was an isolated working-tree overlay, not a Git merge and not a run of all changes in that PR. The raw overlay report's `source` field names the shared base; the two file hashes below identify the overlay exactly.
- Official Godot 4.6.3-stable, build `7d41c59c457bd5a245092b4e7eb2d833e3b3f8c3`, executable SHA‑256 `f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3`. Linux x86‑64, headless display + Dummy audio. The Godot report exposes configured `mobile`/`vulkan` strings; **neither establishes a live Vulkan swapchain or any rendered frames here**.
- [Original prepared artifact 16884718147](https://github.com/Khayom1/orom-game/actions/runs/49544759209/artifacts/16884718147): digest `0a13ed9a6eaf72315304651e35d706911adf40b76fd0b91312968ee3e71fef79`. Original restore tool verified provider, ZIP and members (94 raw writes, 136 identical tracked, 218 discarded import sidecars), then fresh imports, compression, 217 checked texture headers and 48 baked settlement meshes passed. Overlay reused those identical imported assets and rebuilt all 48 settlement meshes.
- [Fixture](local_readiness_probe.gd) SHA‑256 `146be59efe002d4fb0b5de8b36d5c56ea52b7fe82129b6996891a529a000daf4`; copy to temporary `qa/local_readiness_probe.gd` **only in an isolated checkout**, never during a frozen CI run. It extends the exact `qa/render_budget_capture.gd` with SHA‑256 `cad264e00f408fe634e23c6d475b0fe0b0b4b51c280c185ba3ec7e5a7b958406`. Ran `--headless --audio-driver Dummy --path . --script res://qa/local_readiness_probe.gd` with independent scratch XDG dirs. Uses actual main scene, player relocation/focused camera, original `settle_scene` 90s readiness/1500ms stable, and ordered coast → village transition, but skips rendered setup/readbacks, warmed ABBA samples and actual fog pixels. A fresh process was used for each case. Both exited zero, source fingerprints stayed unchanged during each measured run, and the normal audio retirement gate passed.
- Baseline layout SHA‑256 `c88c6230f3f814ed9686c1d4e5a3cb6fcafafca7fd3cdd48da7a79b79c93f513`; manifest `af4edb931b8f659c7475e508b669d06b1b57256f1b1ad46d24aa98b5d33688cc`. Overlay layout SHA‑256 `0299e00b853588e680de0c5ca5705ea92a975640364a1ae9c9e290f745433fb5`; manifest `f9ef825c60e9c98b09ff09607ca1f3bf206d49d3989ae94a1f0446292cf721a7`.

## Actual observations

| Metric | [Baseline](baseline.json), 03:03:45Z | [PR #10 overlay](pr10-overlay.json), 03:05:03Z |
| --- | ---: | ---: |
| Coast ready, elapsed ms | PASS 4782 | PASS 4337 |
| Bogiston ready, elapsed ms | PASS 15695 | PASS 10651 |
| Bogiston cumulative decor work, ms | 633.328 | 332.336 |
| Bogiston peak indivisible grass step, ms | 13.671 | 2.001 |
| Soft decor-budget overruns, cumulative | 13 | 7 |
| Peak settlement build, ms | 10.175 | 13.199 |
| Bogiston resident / physics / heightmap cells | 137 / 11 / 11 | 137 / 11 / 11 |
| Bogiston emitted vertices / triangles | 41,225 / 62,976 | 41,225 / 62,976 |
| Bogiston settled decor; sites/landmarks | 16; Bogiston, orchard, farm | 16; Bogiston, orchard, farm |

Raw baseline SHA‑256 `55530c7da9789a5e5504229554ca343b0b020f4f1254c3c8331de50a4e0069f4`; raw overlay SHA‑256 `4cbb5d91e542ca90c432bfe638b7b88f5193a094bb7a310cac3e7c4eb89bf690`. This single sequential pair supports a reduction in measured headless assembly time for this route; scheduler/cache sampling makes it neither a distribution nor a phone-performance result.

## Comparison with the original failure

[Frozen hosted run 49696076277](https://github.com/Khayom1/orom-game/actions/runs/49696076277); [failure artifact 16952808898](https://github.com/Khayom1/orom-game/actions/runs/49696076277/artifacts/16952808898), SHA‑256 `5c3951e58ca8f174abb976b2ff862f2f75a545ee82fc25b380d8234413bb03e0`. The exact original report recorded 395.676s total, four coast ABBA blocks and images, coast readiness 43268ms, and failure on the next (village) readiness gate. It retained 137 resident cells, backdrop ready, no queue/worker/finalization, but **no rural content witness** for the timeout. The local pair does not reproduce that failure and does not infer whether decor, settlement, cadence or a different condition dominated the hosted timeout.

A bounded hosted diagnostic could keep the original GPU setup and scene transition plus the unchanged 90s/1500ms gate and preserve actual content/trace; it would be investigation-only. The existing frozen workflow is a different full ABBA gate and intentionally rejects the altered observer hash/changed-file set. A future hosted diagnostic requires a reviewed exact-source/observer binding and safe reserved execution; don't move the existing ref or count a fog-only run as full pass. No hosted run was started for this pair.
