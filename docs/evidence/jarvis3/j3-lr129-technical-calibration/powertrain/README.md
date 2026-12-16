# LR-129: sustained speed, gearing and launch validation

Detached follow-on to LR-127/LR-128 (source release `b6a011458cda6d88faa7b4540b2dc9a8e040f846`), for owner request `2fe6f01aeb0547c88a7c6fa5addbfb45d123aa56`. This is measured **native simulation behavior**, not a road test, certified manufacturer match, real dyno/audio, stock merge, Android/device claim, or substitute for condition-matched testing. No runtime correction is shipped. The six chassis/powertrain producer files are read-only and digest-pinned.

## What ran

Godot 4.6.3 `4.6.3.stable.official.7d41c59c4`, Linux x86-64, Jolt backend, paired 60/120 Hz, each replayed twice with identical structured native results. Eight original trim setups, 20 km collision course, clean factory-ish *modeled* chassis mass/radius/drag (not verified road loading), flat dry static surface, no wind or render, each 240 s at full modeled throttle following the declared launch. All accelerations crossed the actual 100 km/h threshold (interpolated in simulated time). A terminal value is the mean of the final 20 s only if both spread ≤0.5 km/h and endpoint drift ≤0.3 km/h. Signed shaft RPM is checked against the actual weighted driven-wheel angular velocities and the exact selected gearing. Torque split is checked per wheel and once only. The two intentionally wrong input routes (double torque and fake wheel angular feedback derived from body speed) caused the expected native failures. `plan.json` digest was sealed before the first performance run, fixes conditions and investigative bands, and is validated before Godot opens.

| Configured LR-127 model | Native 0–100, 60 / 120 Hz (s) | Sustained km/h, 60 / 120 Hz | Factory/period headline 0–100 / max, for triage only |
|---|---:|---:|---|
| Astra G Classic II PL Z16XEP | 11.90 / 11.28 | 188.22 / 188.21 | 11.5 s / 188 km/h, exact engine/market brochure column not split by body |
| S 320 W220 SWB petrol | 7.93 / 7.93 | 232.09 / 232.07 | 8.2 s quoted factory (not exact-source verified conditions), 240 Swiss shared petrol type |
| Niva 21214 RU 3dr | 17.16 / 17.12 | 147.10 / 147.09 | 17.0 s / 142 km/h, June-2019 factory three-door |
| Land Cruiser 120 LC5 UK Euro IV petrol | 8.66 / 8.67 | **Censored / censored** | 0–100 hold (UK pre-Euro-IV 9.1 s not inherited), 180 Toyota GRJ120R |
| VAZ-21074-30 RU injection | 17.32 / 16.36 | 153.72 / 153.71 | 0–100 hold (16 s from -20 not inherited), 150 exact 2010 manual |
| VAZ-21103 RU 1.5 16V | 13.25 / 12.59 | 178.50 / 178.49 | 12.5 s at full load / 185 early factory trim family; 2004 methods not established |
| VAZ-2106 4MT period fixture | 17.44 / 16.88 | 149.77 / 149.76 | 16 s with two occupants / 152 early base documentation; exact axle and full-load protocol not matched |
| Nexia N100 four-door G15MF | 15.01 / 14.33 | 167.57 / 167.56 | 12.5 s / 163 Benelux GL factory brochure |

Five of six manuals exceed the predeclared **0.30 s** rate agreement on acceleration (Astra, 2107, 2110, 2106, Nexia). Niva and both automatics meet that rate check. All seven settled terminal speeds repeated within 1.0 km/h, but unknown/mismatched factory load, launch, tire and measurement protocols mean all road performance comparisons remain on hold. Output strength at rated anchor, all gears/final-drive/transfer, signed RPM, and sampled full-load **calibration curves** are in each native row. Factory sources don't provide a matched full dyno curve for these exact eight configurations. An in-band diagnostic is not a certification.

## What explains the two highlighted results

- **Mercedes:** 232.089 km/h, 7.911 below the 240 km/h type declaration; the 60 Hz fifth-gear sample has 5744 crank rpm, 4918 shaft-equivalent rpm, 201.86 wheel rad/s, converter unlocked under the frozen WOT logic, 163.46 kW computed net crank/129.41 kW modeled at all driven wheels, and 1756.57 N aerodynamic drag. Common, one-variable sensitivity controls yielded 239.952 km/h at estimated CdA ×0.90, 225.070 at ×1.10, and 228.103 with +15 N·m modeled crank draw. This does not identify exact CdA, locked WOT schedule, or tyre/transmission losses. Mercedes' W220 0.27 published **Cd** is not **CdA** without verified trim frontal area. A real gear/road-load fit is not established.
- **Prado:** 195.244 / 195.196 km/h are transient observed highs, not Vmax. Both rates switch between 4/5 23 times in the terminal 20 s, and span 0.631/0.626 km/h. The repeating pair starts near 50.4 s and persists to the run end. Fifth shaft speed around 3670–3675 rpm remains below the frozen WOT downscale around 3744 rpm; fourth shaft speed around 5140 rpm and loaded crank near the WOT shift RPM make the current schedule susceptible to return upshifts. This is a diagnosis of the existing approximation, not evidence of the real ECU or a 180 km/h limiter. Common sensitivity controls show a stable 209.049 at CdA ×0.90 (lands in fifth), whereas ×1.10 and +15 N·m still hunt. Source evidence did not identify exact Euro-IV LC5 WOT shift timing, grade/circumstance, WOT lock strategy, and complete coastdown coefficients. No tune or target clamp.
- **Authentic identity checks:** Toyota GRJ120R ratios match the cited A750F documentation and European petrol 3.727 final (not 3.909 diesel). 1999 S320 has the 3.07 primary type declaration and a five-speed automatic; internal table remains the previously selected 722.6 family approximation. VAZ-2106 frozen 3.90 and 118 Nm at 3500 are not supported as exact by period 4.10 and GOST 116 Nm at 3000/DIN 118 Nm at 3000 evidence. June-2019 Niva exact performance and later/adjacent ratio variant evidence are attributed separately. No speculative replacements.

## Why the five manual 0–100 rate failures stay open

A second isolated 22-second diagnostic replayed all six manuals at 60/120 Hz twice for three controls each: original RPM-reactive driver, common absolute-time 60 Hz-derived schedule, and common absolute-time 120 Hz-derived schedule. The adaptive lanes retain the original world-space ordering; the fixed setups resample the **same absolute-time** clutch and throttle at each tested rate. Replay checked exact gear-edge timestamps up to sampling quantization, clutch/pedal equality at common checkpoints, and matching initial adaptive baseline within 2 ms; this last check is fixture consistency, not a change to the 0.30 s baseline acceleration gate.

| Manual | 60/120 0–100 gap, adaptive / fixed 60 schedule / fixed 120 schedule (s) |
|---|---|
| Astra G | 0.624 / 0.551 / 0.688 |
| Niva | 0.034 / 0.057 / 0.035 |
| VAZ-2107 | 0.959 / 0.753 / 1.101 |
| VAZ-2110 | 0.660 / 0.288 / 0.665 |
| VAZ-2106 | 0.555 / 0.418 / 0.724 |
| Nexia | 0.682 / 0.665 / 0.752 |

The original five failures are unchanged. Four remained outside 0.30 s under both fixed command schedules, so different upshift timing is insufficient to explain the rate dependence. At 2 s, before the first shift in either VAZ-2107 adaptive run, the command is the same (clutch and throttle each 1); driven tread exceeds body speed by 5.846 / 3.070 m/s, while body speed is 14.528 / 18.039 km/h at 60/120 Hz. This isolates the wider coupled transient, not a single proved source line or a fix. `clock_receipt.json` contains raw checkpoint values and all six outcomes. No launch parameters were updated.

## Replay

From this directory, with the official executable and read-only published producer checkout containing `lanes/chassis/` and `lanes/powertrain/`:

```sh
python3 -B -O partition.py --godot /path/to/Godot_v4.6.3-stable_linux.x86_64 --lanes /path/to/lanes
python3 -B -O clock_run.py --godot /path/to/Godot_v4.6.3-stable_linux.x86_64 --lanes /path/to/lanes
python3 -B -O compare.py
python3 -B -O -m unittest -v test_files.py
```

Run `partition.py` alone to verify identical raw reconstruction without Godot. `run.py --capture <new raw file>` produces the full native canonical receipt; the three compact trace shards retain every data point losslessly and satisfy repository text-blob size limits. `native_receipt.json` is the small index/summary (semantic measurement path example `/observations/mercedes_s_class_1999/at_hz/60/top_kmh`). Complete raw receipt SHA-256: `52ef871658d26fd23a7fe83581fd9224e805971ff0828a33cc8631dd79750036`. The [reference matrix](reference_matrix.json) documents evidence class, precise page/row and market/edition limitations for each value. Physical corrections would need externally supported, exact-variant evidence and an independent successor, not a rewrite of these bytes.
