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
