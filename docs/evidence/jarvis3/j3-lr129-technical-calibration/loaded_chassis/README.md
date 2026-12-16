# LR-129 loaded chassis and clearance witness

**933 native execution checks, no execution failures** on official Godot 4.6.3/Jolt at 60 Hz. The two full suites used independent source acquisition (the exact Git commit/tree/blob pair and separately hydrated files) and produced byte-identical receipts. Passing the test run does **not** pass real-road calibration, laden clearance, legal axle capacity, fitment or product integration. All source exceptions remain in the result.

The original chassis bytes come from sanitized LR-128 predecessor commit `b6a011458cda6d88faa7b4540b2dc9a8e040f846`, tree `6e980ce8ddffe1af5834007324ec9c9740115ccf`. Both exact source Git objects and SHA-256 digests are pinned in `load_protocol.json`. The predecessor and published candidate were not changed. The suite reads no engine, world/production adapter, art, user game state, or device.

## Passive mass study versus source-constrained ballast

- **Curb:** exact predecessor body, masses, geometry, springs, dampers, tire curves, radius and hull.
- **Centered gross-mass stress:** change the body's inertia and mass by adding a uniformly distributed 1.10×0.40×1.20 m box centered on the original CoM. The springs, tires, brakes, and hull are unchanged. Permitted gross mass specifies a **weight**, not an axle load or cargo placement. The centered cases are intentionally **not** asserted road-legal loaded configurations.
- **Separate axle-constrained research fixture:** match the mathematical cargo center to an allowable axle band or a stated period handbook distribution. For caps only, the target is a synthetic midpoint inside `GVW − rear cap ≤ front ≤ front cap`, never the sum of caps or their interpretation as actual axle loads. The dedicated test subclass only corrects the inherited zero-CoM point-velocity assumption after shifting the CoM; mass/inertia follow a parallel-axis calculation. It changes no calibration parameters and is not an integration candidate. Toyota's synthetic midpoint miss is retained, even though the resulting steady axle masses are within the published caps.

| Model | Predecessor → gross (kg) | Centered gross static lower hull (mm) | Centered gross dry / wet / gravel stop (m) |
|---|---:|---:|---:|
| Astra Classic II | 1070 → 1610 | 93.34 | 29.04 / 41.10 / 38.61 |
| Mercedes S320 SWB | 1695 → 2300 | 97.52 | 28.35 / 40.06 / 39.06 |
| Lada Niva 21214 | 1210 → 1610 | 158.04 | 30.74 / 44.87 / 36.21 |
| Toyota Prado LC5 | 2050 → 2850 | 173.47 | 32.26 / 42.01 / 35.17 |
| VAZ-2107 | 1060 → 1460 | 101.83 | 29.37 / 46.44 / 42.77 |
| VAZ-21103 | 1035 → 1510 | 110.16 | 31.43 / 47.72 / 44.91 |
| VAZ-2106 | 1045 → 1445 | 118.74 | 31.18 / 49.08 / 44.98 |
| Nexia GL 4dr | 1010 → 1530 | 89.67 | 30.87 / 45.43 / 42.70 |

This is an isolated chassis, not actual vehicle braking performance. All 60 braking runs approach 80 km/h on one dry lane with external wheel torque. Crossing the entry threshold sets that torque to zero and applies full service brake and the named dry/wet asphalt or gravel calibration. Stopping distance uses actual rigid-body displacement and the interpolated 0.10 m/s endpoint; no velocity gets assigned directly. The 10° packed-dirt grade (35% wetness) uses identical **absolute** total drive torque per trim (derived from the curb reference only), with a neutral same-mass control. Both forward and rollback were observed. All 20 static cases satisfied the 3% tire-supported weight check and 6 mm linear spring plausibility check. The 70 mm one-wheel cleat has a separate matched level case and active native hull contact observation.

### Results requiring attention

- **Astra:** centered gross about 983/628 kg F/R vs 835/820 published caps. An offset arrangement was about 806/805 kg and within caps, but lower-hull static clearance was just 44.72 mm.
- **S320 SWB:** centered gross about 1220/1080 kg vs normal-base manual 1045/1310 kg caps, corroborated but not resolved on its own by the Swiss combined SWB/LWB record. The offset arrangement reached about 1009/1291 kg and 46.10 mm static hull clearance.
- **Prado:** centered gross about 1539/1311 kg vs period 1290/1800 kg caps. The offset ensemble reached about 1147/1702 kg, both below those caps, but was 23.42 kg from its synthetic target, outside the predeclared 10 kg research bound. This does not argue for changing the vehicle to hit the midpoint. The source axle/weight contexts are not inferred from 4WD trim names.
- **VAZ-2106:** NIИAT's period 662/783 kg loaded split is published axle loading, not a pair of independent legal caps. The source-constrained run was about 654/790 kg, within 10 kg for that test. The curb axle assumption also differs from the source and remains unchanged.
- The source-constrained setups for all four had **native hull contacts during the cleat exercise**, while all curb and centered stress rows had none. Astra and S320 entered the cleat collider (and also the base plane); Prado and 2106 contacted the base plane during the exercise, **not** the cleat collider. This distinguishes static axle-cap feasibility from clearance under articulation, without asserting why the real vehicle would touch.
- **Niva:** 158.04 mm lower-box coarse native loaded proxy is 41.96 mm below the 2019 primary manual's 200 mm laden minimum value at 315 mm static tire radius. It is not a like-for-like pass/fail: the chassis has a fixed 335 mm effective rolling radius, different tire geometry, and no equivalent factory clearance point. Hold OEM clearance equivalence. The prior homologation's axle values are documented context only, not used for a 2019 cap decision.
- **Nexia:** the Daewoo Motor Benelux four-door GL 55 kW 5MT brochure shows 990 kg empty and 1530 kg permitted; predecessor's 1010 kg curb estimate is retained and differs by 20 kg. Secondary 1460 kg figures for alternate market/approval remain unadopted. VAZ-21103's 1510 kg test is the period factory album's 1035 kg plus 475 kg, not an independently verified exact 2004 homologation cap.
- VAZ-21103 synthetic centered gross dry stop (31.43 m) is below the early 21103-family 38 m maximum under its stated 80 km/h protocol. The 2004 same-brake protocol is not verified. The later 2106 manual's 43.2 m is different source context from the NIИAT 38 m table whose protocol is incomplete. Neither is a homologation pass. No model has an adopted OEM wet/gravel/grade or tire-grip fit reference here. The 2107's documented 90 mm catalyst value is point-specific and is not compared directly to the model's box location.

The protocol declares independently: actual mass tolerance 0.05 kg, static force error 3%, linear sag difference 6 mm, entry ±0.12 m/s and pairing ±0.14 m/s, tire force-circle roundoff 0.08 N, named axle target tolerance 10 kg, and a 0.50 m numeric allowance around a documented stopping-distance upper bound (one 60 Hz step at 80 km/h uses about 0.37 m). The 10 mm clearance-resolution context only highlights coarse differences; it does not fix unequal load, radius, or measurement points. An unresolved source comparison never silently becomes an execution pass.

## Reproduce

```sh
python3 -B run_native.py --godot /path/Godot_v4.6.3-stable_linux.x86_64 --git-dir /path/local-orom-bare.git --compare receipt.json > /path/replayed.json
sha256sum -c SOURCE_SHA256SUMS
```

Or use `--hydrated-root` with the exact sanctioned candidate directory containing `runtime/chassis`. No fetch by the runner or automatic input-preference change. The native tests use real `JoltPhysicsDirectSpaceState3D`, and the frozen Linux x86-64 engine executable SHA-256 was `f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3`. Local copies and full raw logs go to ignored `.runs/`. A negative test altered a producer byte using a disposable copy and was refused before native launch.
