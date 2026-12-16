# Independent decor-cadence evidence and Android upgrade preflight · 16 December 2026 UTC

## LR-022 / LR-031 / LR-034: matched native decor test

Control is [#11 at e36e9fc](https://github.com/Khayom1/orom-game/commit/e36e9fc7004dbedf0a9ae48f85ee0e9da1a5d362). Candidate is the matching two-file native overlay from [#12 at 9919c42](https://github.com/Khayom1/orom-game/commit/9919c42e9e00462978df1d9ea9c4cf7f54552128): `game/rural_world.gd` SHA‑256 `2f7e80706394b42d4d32c658024eebcc682a6888c65148b46c30a1c36b3a08cb`, `assets/rural/manifest.json` `a36d66288b9dd6e7cd6c07ee73070fe806451c9e3e239372a6754b8230d0242c`. All other tracked worktree files matched the control. Both isolated checkouts passed 217 native texture header checks and 20 rural-asset manifest checks from the same imported toolchain and assets.

Real production `RuralWorld` processing via [the cadence fixture](../../../qa/rural_decor_cadence_test.gd), exact fixture SHA‑256 `2905fec50bc476a2bf138a81cb239e3e21ffcb95695e07bb042971fd3e01e429`. The fixture uses the same canonical coast and Bogiston coordinates, *production* process callbacks, 90s elapsed / 1500ms stabilized, no sleeps or fake `_process` delta, but intentionally isolates decor from the terrain worker and renderer. Engine: official Godot 4.6.3, build `7d41c59c457bd5a245092b4e7eb2d833e3b3f8c3`, binary SHA‑256 `f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3`, Linux x86‑64, headless/Dummy audio. Tests ran serially, 03:32:26–03:33:42 UTC. The first fixture-only typed-array refusal is [retained](refused-typed-array.log), was corrected at the fixture boundary, and is not an accepted run.

| Bogiston readiness | Before | After |
| --- | ---: | ---: |
| Uncapped control | [5.544s](before-uncapped.json) | [5.576s](after-uncapped.json) |
| 5Hz, actual callback median 200ms on both | [41.593s](before-5hz.json) | [9.790s](after-5hz.json) |

Four exits zero, 13 checks per run. [Mechanical comparisons](comparison.json) verify all 18 settled cell keys, exact native transforms and collider hashes, old fixture signatures, no visible/collidable partial state or slot overflow, 8 live coast and 100 live village trunk probes, and retirement. At 5Hz the candidate records 18 worker starts, no fallback/discard and no worker on the main thread; largest worker task elapsed **56.446ms**, not thread CPU time. The uncapped control shows no observed speedup. These observations do not close the [hosted Mobile/Vulkan ABBA failure](https://github.com/Khayom1/orom-game/actions/runs/49707627329), verify GPU/phone FPS, validate commercial quality, or endorse production publication. No full Actions rerun triggered.

## Exact-source Android gate

[Actual #11 preflight](android-preflight-11.json) rejected `versionCode=16` for an update from accepted code16. Five offline checker tests passed. The last verified APK remains [source16](https://github.com/Khayom1/orom-game/actions/runs/49544759209/artifacts/16883639785), signed ARM64 `com.orom.stillwaters`, 169,936,436 bytes, SHA‑256 `6500525412914af9fd29e523c77872142275a533bb189ab1bf9e364b8596239f`, accepted v2/v3 signer `f7f91fe09624813a3974e320ddbd7a2f888a5b1363fe5097b1621bff351c8162`. Signed candidate acceptance needs an exact combined commit with a code >16 and the already accepted development identity, original full CI/report assembly, official `aapt2` and `apksigner` checks, plus actual in-place device/restore testing. No new keystore, APK, test device or installation was obtained or changed.
