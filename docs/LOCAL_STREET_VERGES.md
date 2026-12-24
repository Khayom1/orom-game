# Local street greenery follow-up
Independent small follow-up to the region-wide architecture/civic art set.
No edits to its 76 published/packaged files and no new mesh or texture
downloads. This addendum dresses the actual local mapped streets in Panj,
Yozgand and western Dehbaland, not the already-detailed 7.198 km trunk road.

The deterministic bake uses existing mapped road widths, known adjacent
road/path segments, building footprints, current family & Dehbaland lots,
civic polygons and gate routes, frontage borders, village line corridors,
and the original trunk route and authored verges. The original native
village no-plant polygons and water masks and existing tree positions
reject extra candidates at runtime. These are illustrative artistic
placements, not surveyed individual stems.

Native source admitted 4,288 additional positions: 176 detailed trees,
3,246 clumps of native sedge/grass and 866 native shrubs. Panj 1,781, west
1,560, Yozgand 947. A rejected 361 source proposals are not counted as
rendered art. All are drawn using existing exact near/far tree and herb
meshes and materials. Original historical greenery inventory (667 trees)
is unchanged. New woody stems join the existing compact Solo trunk-core
contact index; leaves and low plants are nonblocking. Two new batches
at most are constructed per processing frame, grouped in 64m cells;
low plants use separate 147m/185m wake/release range and exact occupied
bounds. Trees follow original near/far art distance profile and similar
stream range. No per-plant scripts, timers or bodies.

Native 4.6.3 QA: qa/yozgand_local_street_plants_test.gd, 5,282/5,282.
30/30 actual bark collision rays; 960 shared native mesh assertions.
Peak 53 tree groups and 23 herb groups in tested visits; all extra
groups released at middle of original country road. This isn't an Android
GPU/FPS benchmark. Generate source with:
python tools/geography/bake_local_street_verges.py
