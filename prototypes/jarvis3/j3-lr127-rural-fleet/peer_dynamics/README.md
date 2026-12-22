# LR-127 independent coupled dynamics witness

**498 checks passed** against the exact six read-only chassis/powertrain source files on official Godot 4.6.3 (`7d41c59c4`) at a 60 Hz physics tick. The running backend identified itself as `JoltPhysicsDirectSpaceState3D`. Two complete executions, through normal and optimized Python runners, produced byte-identical canonical receipts. This is not the producers' held-input virtual drum, not a chassis-only test with invented wheel torque, and not the separate stock or integration candidate.

Each physics frame reads the actual prior dynamic tire angular velocities and signed longitudinal body speed, independently verifies the driven-wheel weighting, passes them to the exact engine/gearbox, and returns its signed frame-average **total** wheel torque through the chassis split. The following native frame independently checks total and individual slot torque, shaft RPM, and the per-contact friction bound. No driver command writes body velocities or transforms after the spawn pose. A deliberately doubled route was detected on 125 frames (largest routing difference 3369.85 N·m); a modified producer byte is refused before Godot launches.

## Measured on this synthetic course

A generic fixed driver opens and re-closes manual clutch over upshifts, uses a manual prelaunch setpoint and WOT forward acceleration, and allows the two autos to choose their own gears. Distances use actual chassis displacement, crossing times are interpolated over adjacent 60 Hz samples. The cap is 45 simulated seconds and 800 metres, neither censored any result. These are game behavior with estimated chassis calibration and openly modeled driver inputs, **not manufacturer performance figures, measured road times, human driving, or device/render/stock readiness evidence**.

| Exact model key | 0–100 km/h | 402.336 m |
|---|---:|---:|
| `opel_astra_g` | 12.395 s | 19.001 s |
| `mercedes_s_class_1999` | 7.945 s | 15.938 s |
| `lada_niva_4x4` | 16.500 s | 20.636 s |
| `toyota_prado_120` | 8.679 s | 16.459 s |
| `vaz_2107` | 17.347 s | 21.417 s |
| `vaz_2110` | 14.309 s | 20.249 s |
| `vaz_2106` | 17.065 s | 21.076 s |
| `daewoo_nexia` | 15.377 s | 20.478 s |

- Real forward load, partial-clutch slip or converter multiplication, and sequential upshifts were observed on all eight. No sprint powertrain input faults or stalls were logged. Explicit moving reverse requests retained the original forward gear in both manual and automatic negative controls.
- From matched 11.50–11.56 m/s entry, full-service stops were 6.98–8.29 m dry versus 11.12–12.94 m wet. At brake onset manuals opened clutch; automatics remained in Drive. The matched 1.30 s steering probe showed 4.27–5.08 m lateral travel dry versus 2.90–3.43 m wet. Integrated drivetrain response is still part of each run; this is not a friction-coefficient identification experiment.
- On the 10° wet packed-dirt grade, powered runs climbed 1.38–11.18 m while matching neutral bodies rolled back 7.79–7.99 m; the reverse cases moved 4.55–5.53 m backward with negative speed, driven-wheel speed and output torque.
- The dedicated wet brake falsifier opens versus deliberately holds manual clutch, leaving the rest of the input matched. Astra and 2110 with clutch held stalled while the body was still moving at 0.788 and 0.804 m/s respectively; driven wheels read zero. Both clutch-open cases stayed running. This does not imply a particular body-speed-only release rule for every vehicle.
- Both automatics in a coupled rolling run reached full converter lock in 4th, produced negative wheel torque on throttle lift, then unlocked and selected 3rd on kickdown. Mercedes and Prado peak overrun torque was about −96.9 and −112.9 N·m respectively in this fixture.

## Reproduce or refuse

```sh
python3 -B run_peer.py --godot /path/to/Godot_v4.6.3-stable_linux.x86_64 --lanes ../lanes --compare receipt.json > /path/to/replay.json
sha256sum -c SOURCE_SHA256SUMS
```

`input_pins.json` identifies the owner directive and the exact producer file/digest/size allowlist. The runner reads originals, writes a fresh local test workspace inside ignored `.runs/`, and fails rather than use newer or partial input bytes. The parent may supply another read-only directory containing these exact six bytes in the `chassis/` and `powertrain/` layout. `receipt.json` has the actual coupled results and provenance. Exact byte comparison refers to the verified engine/host; independent builds can rerun the bounded physics gates. This detached witness does not load stock, art, saves, regressions from other lanes, CI, or an APK.
