# Panj mapped junction surface precedence
The photographed Akbar Sharifi junction is the intersection of mapped
paved way 1595525913 and unsealed side way 377332227 at (3036.38, 5512.67).
The old bake extends side-lane strips through the joining vertex. On
independently sampled terrain triangles the dirt or raised gravel shoulder
can protrude over the main asphalt. This fix does **not** edit roads'
horizontal centerlines, widths or grades, curbs, territory, lane access
or any solid collider.

The offline Panj resolver subtracts actual paved triangle footprints from
overlapping unsealed visual triangles only. Raised loose-gravel shoulder
triangles are clipped where their original grades protruded over asphalt;
normal underlays beneath pavement stay unchanged. Convex half-plane
subtraction keeps all unsealed portions outside these footprints. Added
intersection boundary vertices use barycentric interpolation on their
old visual vertex plane, preserving metric UVs, tints and road-type data.
No new overlay, screen-space mask, shader, runtime callback, material or
draw group is used. Future Panj mapped-quarter bakes run the same resolver.

Native Godot 4.6.3:
- 5 of 31 existing mapped Lane render nodes adjusted: 24 unsealed and
  7 shoulder triangles intersected, 111 interpolated vertices added.
- Original 676 paved asphalt triangles and 14,886 solid colliders
  remain unchanged. All original scene nodes, transforms, non-road
  shell geometry, road vertex/metric UV prefix and surface colors retained.
- Old visible overlap 99.47886 m² dirt + 19.09076 m² raised shoulder;
  after saved-scene readback both 0.0 m².
- Old unsealed surface area 16,016.66 m²; remaining 15,917.16 m² (99.38%).
  Removed visual area was entirely under existing pavement.
- New vertex interpolation worst plane deviation 0.00000156 m.
- The named intersection has asphalt and no unsealed triangle at its
  centre. Original unsealed branch remains present 6 m from centre.
- qa/panj_paved_junction_readback_test.gd: 442/442 native assertions.

Reproduction/verification (from imported native project):
1. Extract pre-fix Panj base from the original project commit:
   git show ee2859ce81dbc7e9e4138bd1e3cc687998b28287:assets/panj_quarter/base.scn > /tmp/panj-original.scn
2. With Godot 4.6.3, OROM_PAVED_INPUT=/tmp/panj-original.scn and
   OROM_PAVED_OUTPUT=/tmp/panj-fixed.scn, run the headless script
   res://tools/geography/resolve_panj_paved_junctions.gd.
3. OROM_PAVED_BEFORE=/tmp/panj-original.scn and
   OROM_PAVED_OUTPUT=/tmp/panj-fixed.scn, run the headless test
   res://qa/panj_paved_junction_readback_test.gd.

Readback verifies geometry, not measured Samsung Galaxy A35 frame rate.
