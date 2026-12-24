# Code33: through-road and local-civilian density

Baseline is the published ee2859ce81dbc7e9e4138bd1e3cc687998b28287. This change retains the mapped road geometry, physical cast/braking/axle checks, established pull-aside behaviour, driver/taxi identity and 7 licensed vehicle categories. No additional NPC meshes or downloaded textures. It does not alter Friends timetable or replication and adds no second local AI in Friends.

* Solo through-road daily finite departures increase 47 → 106, while the original 31 network departures and IDs are preserved. Original 57/28 launches remain; inserted daylight gaps maintain a minimum 14 game minutes (=14 real seconds). Additional Solo IDs have their own day namespace. Late-night/terminal cap stays two, motorway bubble rises from two to four. All cars honor the same existing physical lane, spawn gap and camera/handset guard; scheduled cars do not teleport into view.
* Local anonymous recurring slots increase 18→23 in Panj and 19→27 in the village/west area, distributed along the same 26 roads. Longer paths use half/quarter-cycle staggering without modifying the previous primary route or phase. Day caps change village 2→3, Panj 3→4; night and short loops remain sparse. The shared detailed driver/cabin cap stays one, and no close followed body is evicted merely because capacity was raised.
* Known solid paint surfaces get a restrained clear lacquer lobe, less rough exterior paint and dielectric window highlights. Extra anonymous trips vary amongst plausible subdued paint colors when the authored material is untextured. Authored albedo/roughness textures, atlas-painted vehicle bodies, transparent window modes, original fleet paint and other material slots remain intact. No new lights, reflection probes, draw calls or shader passes are introduced by this finish change.

## Actual native matched test

Godot 4.6.3 desktop headless, production title/touch opens Solo, 1440 physics frames per window at 13:00. Existing observer spots near Panj roads, western village roads and 3600m on the through route. Counts are sampled nearby moving bodies within 150m, and separate frustum-intersecting counts, not pixel visibility. Both versions use unchanged map geometry.

| Place | Moving car-frames before/after | In-frustum moving car-frames before/after | Peak moving | Peak bodies |
|---|---:|---:|---:|---:|
| Long road | 1,403 / 3,611 | 518 / 1,667 | 1 / 3 | 2 / 4 |
| Panj | 3,409 / 4,104 | 742 / 944 | 3 / 4 | 4 / 6 |
| Village/west | 1,237 / 2,624 | 266 / 883 | 2 / 3 | 2 / 3 |

All three upgraded windows pass the identity, nearby spawn/removal and hull-overlap guards; zero observed overlaps, pops-in or pops-out. Four original owner identities kept, and existing Panj bonus BMW is allowed to stream at its documented parking position. The unchanged baseline Panj test also passes when the same optional-fifth-car assertion is used.

A separate normal stock-Solo forward traverse of 7334m including town approaches (4999 physics frames) from game minute 565 saw all seven real models within 162m and within 35m. Sixty-five distinct live bodies, 76 skin mounts, zero new skin mounts in the active drawing envelope, peak four corridor bodies and one detailed rig. One already-existing skin was visible on the first sample after the diagnostic observer moved, not a new mount.
The cadence check also passes 5/5: all legacy departure IDs/times retained, day boundaries distinct, all 26 mapped routes primary phases intact and actual supplemental phases checked.

The baseline checkout lacks desktop WebRTC native library, player.glb and one district audio import. This work does not replace them. No physical Samsung A35 performance test, texture-quality reduction, or claim of high-end GPU-equivalent renders.

Reproduce:
```sh
godot --headless --single-threaded-scene --fixed-fps 60 --script qa/world_traffic/observed_density.gd -- --android-safe-profile --zone=trunk --minute=780
godot --headless --single-threaded-scene --fixed-fps 60 --script qa/world_traffic/staggered_timetable.gd -- --android-safe-profile
godot --headless --single-threaded-scene --fixed-fps 60 --script qa/world_traffic/forward_commute.gd -- --android-safe-profile --minute=565
```
