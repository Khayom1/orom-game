# JARVIS 4 — Four exact dressed outsole geometric screens

Read-only geometry on frozen Godot 4.6.3 CPU-skinned exports; no changes to a GLB, renderer, animation, sample, physics transform, collider, offset, synthetic floor, APK, world, or game. For three-dimensional drift only, add the prescribed forward +Z translation to two explicitly named soles. Raw sole minima are Y-up against nominal mesh-sampling Y=0. This is **not** floor penetration in a running game, full-motion acceptance or hardware testing. Walk rows include every authored 60 Hz key in one cycle, including coincident end; idle only its selected keys. R02 Mavluda, occupied H12 Mahina, occupied C8 Mehrzod, occupied R02 Davron.

| Model | Walk keys | Bind lower plane (mm) | Raw minima, planted flat (mm) | Raw whole-walk minimum (mm) | Exact design / slower drift (mm) |
|---|---:|---:|---:|---:|---:|
| Mavluda | 58 | −7.000 | ≈0 | ≈0 | .000567 / 60.000179 |
| Mahina | 57 | −7.000 | ≈0 | ≈0 | .000355 / 60.000096 |
| Mehrzod | 53 | −7.000 | −7.000 | −7.992 | .002930 / 53.333643 |
| Davron | 65 | −6.000 | −6.000 | −22.505 | .000704 / 70.000014 |

The deliberate wrong speed is 0.20 m/s below each actor's authored speed; it distinguishes stationary-plant drift from height datum. Mavluda and Mahina already align sampled flat sole height in the authored clips at Y=0 even though bind soles sit lower. An across-actor fixed lift would therefore break those clips. Davron’s lowest samples are right key 8 and left key 40, just before each official flat-plant window. This is substantially worse than the flat-foot raw datum and calls for measuring fitted outsole rotation and toe/heel transition, not indiscriminately shifting model or capsule. Mehrzod is a different condition near a stable −7 mm raw datum, not evidence for a global patch. Preserve held originals.

Exact geometric report SHA256 `949be325edacd50c29864a3289503f7d40cacf2649df2f022cc9ebe0fd9c6d8d`, second independent all-input execution byte-identical. Exact manifest SHA256 `82bcbc9240e5d81d037a58b4e8d4764759c49fa22fdf04c585ca261cee0819bd`, repeat command produced identical output from a separate working directory. CLI pins each actor GLB, native schema, pose binary and original gait-fit specification, named sole signs, sample coverage and extra optional digest. Expected rejections: wrong scope/forward axis/binary digest, actor substitution, swapped sole names, unlisted final walk pose, and invalid actor/digest; no JSON produced on reject. All old Davron per-side numeric values and key windows were reproduced exactly. Source SHA256 `405b1c94c98b6b233bd7a2759ae7a75c58d0ef26928386e416a224d75890aa83`. None are release or native game claims. **0/40 complete.**
