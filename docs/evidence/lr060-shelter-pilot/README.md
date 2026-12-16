# LR-060 · Empty shelter prototype and first plan-sized site survey

**No production installation.** Two distinct results on exact [#30 `e9421b6`](https://github.com/Khayom1/orom-game/pull/30):

1. Original generic compact shelter/station source for the unassigned `bog_family_03` fixture remains review material only. It has real gate and both finite transfer channels in its code but has **not passed physical placement or ordinary-use tests**. Native `6810759` at `(-299,817)` rejected an existing body and 33.967–35.444m sampled surface. No object was placed. Refused JSON SHA-256 `435ef607234fa35ed7b20d0585b47ce64b0ed86f933b347294c8a12e354a0869`. The subsequent paper candidate `(-291,841)` was also rejected, overlaps the separately reserved p023 west yard, and has been removed from the fixture. No other plot, branches, family data, roads, or content will be moved to make this pass.
2. The default QA now only surveys existing Rustam/Mavluda family `bog_family_01` / `bog_home_01`, the real binding preserved in [#40](https://github.com/Khayom1/orom-game/pull/40). Native proof is pending on this exact revision. No spawn or station setup code is invoked. The dimensions mirror the **unbuilt** cattle proposal [#61 `2618c9a`](https://github.com/Khayom1/orom-game/pull/61): distinct 8×6m outdoor x[-295,−287], z[756.2,762.2], adjoining 4×3m indoor x[-293,−289], z[753.2,756.2], and existing-terrain access 1.8m wide. Survey rejects blocked/wet/unsupported native volume and intersects no protected route or parked bay. These are candidate net areas, not welfare advice, evidence cattle fit, or proof of functioning care.

Existing west yard fixed tree roots at x−288.5, z769 and 783 remain untouched. The nearest proposed enclosure edge has at least 6.8m z separation from z769. Proposed outdoor west edge at x−295 leaves 5m to the procedural-tree root-exclusion boundary; protected shed roof region x≥−293 is farther. Actual collider query includes both real decor cells and volume margins. Exact #38 loaded candidate bay bounds, #40 infill and the agreed p023 house/yard/approach rectangles are used as conservative source exclusions; no candidate homes or fleet changes are imported to this review.

Reproduce with exact pinned Godot 4.6.3 in an imported disposable checkout, external HOME and fresh bake:

```sh
godot --headless --path . --audio-driver Dummy --script res://tools/bake_settlements.gd
godot --headless --path . --audio-driver Dummy --fixed-fps 60 --script res://qa/livestock_shelter_test.gd
```

[IFAD Tajikistan](https://www.ifad.org/en/w/countries/tajikistan), [FAO's Tajikistan appraisal](https://www.fao.org/fileadmin/templates/tc/tce/pdf/Appendix_7_Tajikistan_Appraisal.pdf#page=55) and the design-only #61 inventory inform the seasonal shelter concept. The runtime sketch is original procedural geometry using existing project textures, not a real measured house or actual stocked farm. No asset downloads, production hook, network/save change, cattle/hen/goat movement, Android or release claims.
