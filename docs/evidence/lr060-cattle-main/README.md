# LR-060 · Adult/calf fixture in actual Main (isolated review)

**Isolated native QA: 12/12, no default gameplay activation.** This QA-only Main entry point
shows what the independently reviewed procedural visuals and physical movers
do together in one isolated offline scenario. Default gameplay does not call
the adapter. Do not merge the fixture as a game feature or infer that any
household has acquired live livestock.

## Locked source

- Actual Main and rural world: [#30](https://github.com/Khayom1/orom-game/pull/30)
  `e9421b6f6cc0d0ed65f31fcba5396abb15728cd9`.
- All three files under `game/fauna_art/cattle_*.gd`: byte-identical to
  [#58](https://github.com/Khayom1/orom-game/pull/58)
  `d27ed6fd2a3a04d0ec6a956fba1a23c071a12b6f`. No animation added.
- Both `game/lr060_cattle_*.gd`: byte-identical to
  [#60](https://github.com/Khayom1/orom-game/pull/60)
  `93911dafa3e3c16e148f23e9af0f083b300e5aa1`.
- [#59](https://github.com/Khayom1/orom-game/pull/59)
  `b7ee146a7aa7a3542946aeb2fb129adb9d00ba52` is design/footprint
  evidence only. No gate, shelter, station, terrain or fence is imported.
- [#61](https://github.com/Khayom1/orom-game/pull/61)
  `2618c9a357dc02066c126d130999efbb51bd38a7` supplies only documented
  labels: `bog_family_01`, `bog_home_01`, adult
  `lr060_bog_family_01_cattle_01` and calf
  `lr060_bog_family_01_cattle_02`, approved visual slot zero for both.
  These fixture IDs are not trusted persistent ownership records.
- The #59 exclusions for #38 parking, #40 infill and p023 were checked
  against the footprint. #56 retains the same z792–808 side-row parcel,
  beyond this z756.2–762.2 test. These other packages are not loaded.

## Route and checks

- Yard x[-295,-287], z[756.2,762.2], as independently surveyed. No part
  of the cattle route uses the separate stall x[-293,-289], z[753.2,756.2],
  or the central 1.8 m access channel. Both QA actors start in the west
  strip, x=-293.55 and facing −Z: adult z759.07 toward z757.65; calf
  z761.48 before actual dam-follow via z759.65. Waypoints are placed
  at ray-observed ground after checking actual loaded stock Main.
- Runtime preflight sweeps the full longitudinal rest-mesh envelope
  plus gameplay capsules and 7 cm proxy allowance. It checks enclosing
  approved bounds, finite dry terrain, grade, streamed support and
  possible blocking physical shapes before either actor enters the
  game tree; any mismatch refuses the spawn.
- A single disclosed test-player checkpoint x=-289.45, z761.30
  precedes real W in the east lane to z759.05. Player never traverses
  cattle lane, stall or access. After braking the normal camera turns
  west. Native projected image bounds, torso rays, planar same-frame
  motion and solver contacts are distinct observations; projection is
  not an image. If using a genuine renderer, inspecting the optional
  frame is a separate evidence step.
- Fixed fictional 09:00 only. Actual movers physically translate,
  separate and freeze after the observed pair reunion. Stock art is in
  rest pose, so this is not proof of a walk cycle, hoof planting,
  locomotion animation, Foley, continuous simulation, shelter use,
  authentic care schedules, persistence, LAN, release, or handset FPS.
- Standard headless QA instantiates at most two actors with two distinct
  meshes. It checks the already-reviewed adult/calf near budgets and the
  real player, not the broader LR-060 acceptance populations.

## Reproduce with the normal verified base assets

Prepare a private exact checkout with the standard licensed #30 inputs
and regenerated settlement/dressing bakes using the licensed-assets
workflow. No additional art input is required. Use new external
`HOME` / `XDG_DATA_HOME` directories and the pinned official 4.6.3
engine. This fixture only writes its JSON and optional PNG under
`user://`, never under the source or an existing player profile.

~~~sh
godot --headless --audio-driver Dummy --single-threaded-scene \
  --fixed-fps 60 --path /path/to/exact-checkout \
  --script res://qa/lr060_cattle_main_fixture.gd
~~~

Godot 4.6 contracts: [native overlap/ray queries](https://docs.godotengine.org/en/4.6/classes/class_physicsdirectspacestate3d.html),
[query pose and layer masks](https://docs.godotengine.org/en/4.6/classes/class_physicsshapequeryparameters3d.html),
and [Camera3D projection](https://docs.godotengine.org/en/4.6/classes/class_camera3d.html).
A draft source commit is not a runtime or renderer result.

## Independent native result (warmed, headless)

Exact tested source: [`5bdce4876baf91b02f2bd94b5f0289edc1c29f89`](https://github.com/Khayom1/orom-game/commit/5bdce4876baf91b02f2bd94b5f0289edc1c29f89);
tree `875209ce8930a4472b59b0fd428b6fa16d6a6bf6`. Official Godot 4.6.3 at fixed 60, pinned SHA-256
`f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3`.
Read-only verified #30 input/remap bakes; disposable user state. A second
worker ran the complete test on this exact immutable source: **12/12,
exit 0**, no engine/script error or warning. This evidence-only commit
does not change test/runtime sources.

| Observation | Native measurement |
|---|---|
| Physical preflight | 150 cattle-envelope + 75 Player-lane floor rays; no blocker; sampled terrain 34.0m |
| Visual asset budget | Adult 3,020 triangles, calf 2,652; one opaque surface and independent 27-bone skin each |
| Physical motion on support | Adult 1.228m / 104 supported moving ticks; calf 1.264m / 102 ticks; real-W Player 2.429m / 71 ticks |
| Pair following | Gap from 3.471m at follow to 2.374m; maximum sampled step .03918457m; minimum rest-mesh envelope separation .76055908m |
| Player separation | Minimum Player-to-visual margin 3.46268555m; no Player–cattle solver contact |
| Native CPU camera proxy | 1280×720; adult bounds 164.32×106.42px, calf 102.01×79.46px; two clear torso rays each; capture_saved=false |
| Scope guard | Stock Main has no default pair; both admitted only by isolated QA; deactivation held exact witnessed positions |

Exact SHA-256:
- Engine output: `ad6b095876bc56939abdaf050799cddebbcc3bb06b905c800cfc8c9505c5945c`
- JSON measurement: `ce816ffd7b107af603e175a6ddb26233e3c782de7123736c16aab16748b4cc33`

The #67 physical stall and stations, #66 gait and #62 Foley were not loaded;
there is no care, persistent ownership, rendering, Android or release result.
