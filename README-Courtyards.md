# Rudaki: original frontage walls and access, 111 m design slice

This is an additive Blender authoring pass over the existing independent Panj
stage (Rudaki way 398042157). The map supplies road centerline and neighboring
building locations only. Yard boundaries, access, textures, masonry,
gate shapes and fittings are original artwork: not cadastral lines, surveyed
entries or replicas of real yards. No copied imagery or old game sources, and
no vegetation, vehicles, interiors or people were added.

Six nearby mapped buildings are design anchors. This layer adds 12 varied
limewashed, brick and stone wall wings with graded footing, 24 chamfered piers
and cap geometry, 8 short masonry returns, 6 open arched-lattice gate pairs
with separate stiles, diagonal braces and fitted medallions, 4 twin wheel-track/gap
approaches and 2 staggered paver approaches. Five original tiled textures are
embedded in the GLB. Open design gaps are 3.42–3.62 m on vehicle approaches, and
1.54/1.63 m for pedestrians. Approaches start beyond the public sidewalk;
this does not assert curb-cut accessibility, interior access, openable gates,
engine drivable routes, or playing on a physical Android device. Open gate
leaves sit stowed to the side.

The preflight used 65 court prop/approach footprints and 2,479 rays against
the actual integrated Roads / Curbs / Buildings / Civic layers; reserved pole,
tree root and shallow drainage strips were excluded separately. All 65 were
accepted without conflict, the closest newly authored margin is 0.30 m beyond
the reserved sidewalk boundary, and the original .blend SHA remained unchanged.
No proof of legal property boundaries or Unreal collision. The layer exports
four static mesh batches and 37,806 triangles after replacing the hidden closed
backing of individual bricks with visible material outlines and bevels.

Rebuild using the stage JSON and verified existing Blender source:
  blender -b /path/to/existing/Panj-Independent.blend --disable-autoexec --python-exit-code 3 --python rudaki_courtyards.py -- /path/to/panj-stage.json /path/to/clean-output

Do not overwrite the input project. Panj_Rudaki_Courtyards.glb is the additive
asset; the output Panj-Independent.blend has it already composed and must not
be double-imported. courtyard_footprints.json uses the local station and
lateral coordinates from street_plan.py for other placement lanes.
Run python verify_courtyard_export.py /path/to/clean-output /path/to/original/Panj-Independent.blend
to verify original hash, topology counts, asset closure and the recorded bounds.
The original Panj source surface, roads, sidewalk, roof and district architecture
are unchanged. OpenStreetMap contributors (ODbL 1.0) credit for map reference.
Proofs in inspection/detail are Blender-only, not Unreal screenshots.
