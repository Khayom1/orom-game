# Opt-in Godot prototype: two engineered Panj approach roads

**Not an OROM map change or demonstrated live road.** This runs a separate
minimal scene in a temporary directory, using read-only terrain functions from
the actual game at `3865ebd288784983e529bf129bcb42704f5474de`. It does not
register an opening, village, map pin or occupancy in OROM, or mount or replace
any production terrain or buildings. The user-facing Panj civic location
and origin remain unchanged. The two anonymous test pads never assign
either side to Yozgand or Debland.

## Reproduce

From this directory, using the earlier verified corridor report:

```sh
python3 run.py --game /path/to/orom --godot /path/to/Godot_4.6.3 \
  --corridor-report ../panj_district_corridors/validation.json --out report.json
python3 check_controls.py --game /path/to/orom --godot /path/to/Godot_4.6.3 \
  --corridor-report ../panj_district_corridors/validation.json --out control-report.json
```

Three native terrain files and the housing register are verified against the
pinned blobs. The test builds a smoothed 6.6 m road ribbon, adopts the actual
source height at each existing turnout, and reconstructs 24 m of its existing
motor approach in the fixture without mounting the real district. It follows
the increasing-Z ridge fork and decreasing-Z valley west exit. Missing
outside-region portions are synthetic tangent extensions sized to the actual
distance budget, not geographic measurements. A fixture-only plane beyond
each road accommodates both registered layouts: the larger test envelope is
251.25×189.5 m, including the reserved Debland school space. There is no final
village anchor.

Road and pad geometry generates actual Godot meshes and physics shapes; each
64 m cell is streamed within a 2-cell neighborhood in the fixture, with
shared road vertices across cells. Two pass directions raycast at center and
both sides of the road, then the fixture sweeps each pad and the 40 actual
registered house-gate offsets. The fixture does not simulate an OROM car, car
turning or the OROM production streamer, and has no APK/device timing data.
It proves continuous support geometry and bounded residency *in this fixture*.

## Reproduced scope and results

| | Valley west | Ridge fork |
|---|---:|---:|
| Opposite direction from Panj | Z decreasing | Z increasing |
| Published 3D network from school-side road to tie | 1,318.54 m | 1,066.06 m |
| Engineered 3D extension | 1,681.46 m | 1,933.94 m |
| Calculated route total to anonymous fixture entrance | 3,000.00 m | 3,000.00 m |
| Worst centerline grade of synthetic extension | 0.70% | 2.10% |
| Godot support probes | 1,700 | 1,898 |
| Peak live 64 m mesh/collision cells | 17 | 20 |
| Largest collision support height difference | 0.0013 m | 0.0038 m |
| Raw terrain probes inside current bounds | 904 | 493 |
| Raw native terrain mismatch of design, first 24 m | 5.34 m | 8.28 m |
| Necessary earthwork lower bound, keeping tested centerline and ≤10% grade | 3.08 m | 5.84 m |

All 3,598 normal probes succeeded, including 386 tests per side over the
synthetic pad support and both registries' 40 gates. The probe includes the
old approach strip and new road, but the full existing civic-to-tie leg is
taken from the previous measured graph, not re-driven here. The prototype
range crosses old terrain bounds only through synthetic test geometry; native
terrain is **never** queried outside. No inferred dry land claims follow.

## Live-world blocker and next engineering

Even without adopting the proposed profile, if a road begins at the current
tie height and is limited to 10% grade, its surface may change by at most
0.1 × run in metres. At particular sampled centerline stations in the first
24 m, actual ground changes more than this leaves room for: 3.08 m of terrain
correction at the valley minimum example, 5.84 m at the ridge example. These
are lower bounds for those *particular alignments*, not proof that no nearby
alignment can work. The raw worst proposed-design disagreements are even
larger (5.34 m and 8.28 m). Therefore this fixture does not demonstrate a
safe short change to either live-world junction or absence of stripping,
water, protection, collision or settlement constraints.

Next evaluate a new alignment or formally designed cut/fill and slope
retention against real expanded terrain, preserve the existing road and
sensitive landmarks, and check the actual stock vehicle turning through each
junction. Neither hypothetical pad is buildable until the whole reserve is
surveyed on dry ground, water and banks addressed, parking/gates and Debland
school assigned, old seam maintained, and production stream/collision tests
passed. No physical-device performance claim is made.
