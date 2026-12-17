# B36 — Exact transfer delta: revisions vs distinct NPCs

17 December 2026, 11:22 UTC · Detached verification only.

One script from immutable checkpoint `8639b6c9bad683f58508484c7f60971b927a162b` (pack blob `e3d219d484acc442daef0053a499f3e039d0572d`), pinned companion inputs and two fresh test runs (11/11 both default and optimized Python). Comparison uses identical ZIP deflate level, same inputs within each row, image and repeated binary-view pooling, and asserts direct reconstructed byte equality as well as SHA-256.

| Exact local experimental inputs | Ordinary ZIP bytes | Pooled ZIP bytes | Reduction |
| --- | ---: | ---: | ---: |
| Three revisions of the same actor (Rustam clean plus two held variants) | 78,835,307 | 29,400,560 | 62.71% |
| Two revisions of the same actor (Aziz historical and local neckline trial) | 32,714,039 | 17,156,009 | 47.56% |
| Three distinct current experimental actors | 48,843,731 | 48,602,002 | 0.49% |
| Nine distinct historical experimental actors | 70,521,421 | 68,962,825 | 2.21% |

The nine-actor set contains 104 embedded image occurrences, 94 unique payloads and 136 repeated binary-view occurrences. Every input round-tripped exactly. No archive or source model republished. This tool is useful for transferring several revisions of the same actor, not enough for an actual roster. For packaged size, investigate budgeted reusable assets and explicit near/mid presentation while preserving visual and rig quality. Do not multiply these results into an installed size or claim memory, FPS, gameplay/device/physics validation, phone readiness or accepted art. The individual owner realism requirement remains 70/100; no integration, world, production assets, protected branch, CI/API dispatch, APK or release changes.
