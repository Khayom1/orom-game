# Panj municipal and market vehicles: integration candidate

Based on the 3ff069a district tree. The previous local-only service art was not present in the restore: these four baked assets are newly authored OROM work, not recovered copies or third-party substitutes.

Two existing game services get distinct silhouettes. The clinic uses a glazed high-roof patient-transfer van; the market carrier has a low cargo bed, tied canvas and produce crates. No emergency siren, new vehicle ownership slot, invented route or new police dispatch is implied. An actual seated district character is posed once when the near cab appears. Both hands reach a modeled rim; body geometry, driver and near wheel pivots retire beyond interest. The ordinary civilian sedan and the four owned Opel/Corolla vehicles are unmodified. Far van coachwork and tires are one opaque mesh draw; this excludes the existing independent labels, brakes and contact patch.

Native Godot 4.6.3, in an isolated Linux checkout:

- 4 native near/far scene files, 77,700 bytes total; no external image textures. Static art audit 58/58. Clinic 3,222 near / 930 far triangles; market 3,698 / 1,030. Six vehicle mesh submissions near, one far. No new real-time lights; the timetable and interest caps are unchanged.
- Matched swept envelope and height per service. Initial stock title / Solo runs drove both complete 174.8 m service circuits, yielding to a real pedestrian, returning to the correct curb while preserving the four owned cars. 350 stationed hull samples and 1,400 tire support checks per role. The initial market run also revealed a regional commuter orientation error at the terminal: correction c5c9b42, dedicated lookahead regression 20/20. A passing assertion count cannot override an engine error.
- The 578 baseline Android asset selections are preserved. This lane adds 8 previously published regional runtime scripts and four baked service bodies. Any repackaging must preserve additional files from parallel lanes.
- Render fixtures distinguish model-only angles from a real Solo screenshot with a staged QA camera. Desktop tests, mesh counts and PCK availability are not handset frame-rate, Internet, or GTA parity claims.

Reproduce from a hydrated checkout with Godot 4.6.3:
```sh
godot --headless --path . --script res://qa/panj_service_body_audit.gd
godot --headless --path . --script res://qa/panj_service_cab_fit.gd
godot --headless --path . --script res://qa/yozgand_regional_end_tangent.gd
godot --headless --path . --fixed-fps 60 --script res://qa/yozgand_service_traffic.gd -- --android-safe-profile --medical
godot --headless --path . --fixed-fps 60 --script res://qa/yozgand_service_traffic.gd -- --android-safe-profile --supply
godot --headless --path . --fixed-fps 60 --script res://qa/yozgand_regional_driver_stress.gd -- --android-safe-profile --full-route
```

Offline bake source: `tools/transport/bake_village_service_vans.gd` (not shipped on phones).

## Native gameplay images

- [Clinic transfer, approaching the street crossing](../qa/panj-transport-resume/clinic_transport.webp)
- [Market pickup past an empty crossing](../qa/panj-transport-resume/market_supply.webp)

These are 1280×720 captures from the stock Solo title using Android-safe settings at render scale 1.0; the camera and clock were staged, the moving service and the driver were not. The files use WebP compression only. On the Linux llvmpipe renderer the clinic frame counted 233 visible draws / 414,764 primitives across the *entire* world view; the market frame 121 / 144,099. No phone FPS or visual parity conclusion follows. After recording the captures the software GL renderer reported two 349,524-byte textures during shutdown; a separate stock district capture without the work vehicles reported the same pair. This does not by itself prove a running-game leak or clear all lifecycle bugs.

Before adding test-only scripts to an archive, run the shipping resource closure directly on the **raw** PCK:
```sh
python3 tools/transport/verify_ship_pack.py path/to/Android.pck --source path/to/combined-checkout
```
It must find the direct road/service preloads, real import/remap targets and byte-identical four work scenes and four owned vehicle packs. The original 42a0 terrain/water baseline (before transport and the swale export correction) intentionally fails this test: exactly 13 resources absent. A QA overlay is not a substitute for shipping pack validation.

## Measured acceptance

[Machine-readable evidence](../qa/panj-transport-resume/results.json). On the exact 1405 terrain sibling: full native touched private-car drive 8/8, 7,182.80 m physical path, 45 seams, 7,032/7,032 supported samples, 16 real trips traveling both ways; no errors or warnings in that full run. Both civilian service circuits 19/19 each. Both-direction geometry 8/8, 8,604 tire-strip samples with no misses/overlap. Narrow approaching traffic 8/8, no overlap or stopped ticks. The first geometry-only audit emitted a generic ObjectDB exit warning; the verbose identical repeat exited cleanly. The actual 8752 corrected shipping base (579 selected resources), plus the nonshipping separately sourced transport delta, passed real stock Solo commuter contact 15/15 and original cab fit 16/16. This last test is not the shipping combined APK.

[Raw shipping PCK and unchanged packed gameplay replay for integrated 80ef1df](../qa/panj-transport-resume/final_shipping_resource_check.json). The combined 8752-to-80ef update, including Friends cleanup, added 115,220 packed resource bytes, not an Android frame-rate measurement.
