# Мактаби деҳот · Fictional classroom pavilion

![School geometry, classroom and distant view](school.png)

An original one-room rural school for the fictional OROM valley. This is not a
named school, a real campus layout, a construction plan or a playable scene.
The sign says **МАКТАБ** (school), drawn with original mesh strokes. A shaded
gallery, fluted red roof, warm plaster, painted plinth, timber posts, four
front window bays and visible eaves give the small building a distinct
silhouette. Inside: a board with a chalk exercise, teacher's table, 12 double
desk/bench sets, reading shelf and two simple light fittings. Glass is
opaque stylized color, not optical transmission or a lighting simulation.

## Context and originality

- [UNICEF Tajikistan: Improving School Environments](https://www.unicef.org/tajikistan/stories/improving-school-environments)
  describes window and lighting improvements in rural schools. Framed glazing
  and regular ceiling lights here suggest a refurbished teaching room.
- [UNICEF Tajikistan: education access](https://www.unicef.org/tajikistan/state-childrens-rights/education/education-access-and-participation)
  identifies inaccessible entrances as a barrier. The fictional approach is
  intentionally level and the entrance broad. This does not establish code
  compliance or suggest all local schools have this provision.
- [ADB: education project in Tajikistan](https://www.adb.org/projects/54299-001/main)
  describes classroom projects in Khatlon villages. The isolated pavilion,
  proportions, number of desks, colors, roof and joinery are original design
  choices, not dimensions or plans taken from that project.

All mesh geometry, lettering, colors and placement data are authored here.
No imported photographs, art, models, seals, fonts or identities in either GLB.
The optional preview uses system DejaVu Sans captions, not an embedded font.
No third-party data download or service is needed for the build.

## Installation boundary and static clearances

- Right-handed glTF, metres, +Y up, +Z front. Origin at grade in the center of
  an 11.2 × 8.7 m foundation. Both tiers use this same transform. Keep a level
  pad free of terrain penetration; the skirt extends 0.25 m below grade.
  Reserve at least the union AABB, x ±5.96 m, z ±4.83 m, y through 5.16 m,
  plus approach, camera and surrounding clearance. Do not tilt the floor.
- Coordinates in **school.json** are local. Its `proxies` are body-blocking
  axis-aligned boxes, not physics nodes. The near and far geometry share one
  proxy set. Do not collide the distant shell or remove colliders at LOD swap.
  Proxy groups simplify furniture and occupied side bays and do not model roof
  walking or small trim. The foundation proxy is walkable. The visual floor is
  1 mm above it.
- Enter from +Z toward −Z at x=0. The central strip x ±0.78 m, z −3.56…4.80 m
  and y 0.005…2.25 m is free of both triangle bounds and proxy overlaps in
  the parked pose. **This is a static volume, not a path for a capsule center.**
  Keep the center stop at z −2.78 m, in the 1.58 m clear turning square.
  The nominal entrance is 1.90 m wide; the inward proxy margin leaves 1.88 m.
  Match the external path to y=0 at z=4.35 m. Validate the transition in game.
- Near nodes `School_Door_L` and `School_Door_R` have separate outer hinges
  at x ±0.95, y 0.015, z 2.835 m. Leaves are authored parked flat. Any future
  animator must replace the parked proxies, check the full sweep and clearance,
  and preserve state through transitions; no interaction is shipped here.

## Measured source budget

| GLB | triangles | vertices | primitives | bytes | binary buffer B |
|---|---:|---:|---:|---:|---:|
| near | 4,186 | 8,374 | 3 | 262,448 | 259,588 |
| far | 588 | 1,178 | 1 | 37,676 | 36,512 |

A single reusable matte PBR material with linear normalized vertex tints in
each file. No textures, skins, dynamic lights, alpha passes or external URIs.
Far cuts 86.0% of triangles, dropping moving leaves, furnishings and fine trim.
Keep near for occupancy, interaction or a readable entrance. Start far trials
only when projected building width falls below 100 px and restore near above
130 px; these are proposals, not measured device thresholds. Do not ship this
as a world placement or infer frame rate from primitive counts.

## Reproduce offline

From a copy in a fresh work folder, run `python3 -B build.py` (Python 3.12,
NumPy 2.3.5) then `python3 -B render.py` (Pillow 13 and DejaVu Sans). Build
checks file structure, index range, float bounds, winding versus normals,
degenerate triangles, tier dimensions, triangle and file budgets, and static
clearances. It writes both GLBs and their SHA-256 inventory. The preview rasterizes
the resulting triangle buffers, with a presentation-only ground and synthetic
lighting. No external files are loaded by the model. Blender 4.3.2 imported
both GLBs separately, preserving the expected mesh counts, vertex color
attributes and polygon counts. No Godot navigation, collider import, door motion,
scene integration, gameplay, APK or handset testing is claimed. Keep the frozen
source unchanged until independent review and a later authorized integration.

