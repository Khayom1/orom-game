# Code33, region-wide visible art detail
Base: ee2859ce81dbc7e9e4138bd1e3cc687998b28287, separate world-art lane.
No changes to geography, road centerlines or widths, buildings' footprints,
solid collision faces, vehicle control, traffic, lighting setup, resolution,
interiors, or global renderer settings.

* Real geometry: shallow pilasters/cornices, coated lower-wall rails,
  hand-made sill supports, painted window heads and tiny wall-mounted
  meter/bell fixtures, wholly within existing façade protrusion envelopes.
  The same native geometry kit builds active Yozgand houses and corridor
  exteriors. Its near-only detail adds to the original draw group.
* Panj and Dehbaland near pages append the new tagged geometry; original
  near vertices/UV/colors and index prefixes remain exactly intact. All
  original far shells and collision/base scenes are byte-identical.
  Native 4.6.3 after-write comparison: 1,191/1,191 assertions, 563,868 old
  near triangles retained, 244,540 additional detail triangles in 61
  existing streamed pages (28 Panj, 33 West). Position/color/UV delta 0,
  only sub-quantization normal codec drift ≤0.000129. No extra draw group.
  The six lower Panj houses append 2,900 triangles to 7,835 original
  near triangles; all four collision meshes and unrelated surfaces intact.
* The existing shared plaster mineral shader includes broad worn paint
  courses and damp mineral tones in the original neutral palette.
  Near surface material covers generic and already-baked façades,
  including the old fully authored home exterior-foot shader;
  no additional interior shading or fabricated lighting.
* Existing narrow hard shoulder/coping strips have metric-cut stone
  seams, bevel relief and distinct pigment; no new raised curb or
  road collision. The original civic gutter grates gain fitted metal
  edge straps and flush fixings.
* Panj civic flower beds and existing planters contain individual
  folded leaves, thin stems, curved multi-petal blossoms and seed
  centers inside the same planted footprints. No collision added.
  Each plant uses the existing batched art builder and shares the
  established materials. No image-generation mockup, texture replacement
  pack, paid service or large downloaded material library.

## Native tests
qa/regional_architecture_quality.gd: 962/962, identical original runtime
shell vertices, normals, collision faces and LOD metadata across 279
Yozgand, 239 West, 433 roadside candidate buildings.
qa/world_facade_page_prefix_test.gd: 1191/1191 comparing exact old pages
to separately generated updated staging pages.
qa/world_lower_facade_prefix_test.gd: four original solids, 7835
original near triangles, 2900 added, zero mismatches.
These are native geometry and scene checks, not proof of mobile FPS.
