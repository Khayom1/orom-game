# FAUNA-03 — close goat anatomy and opaque materials

This is a source-preparation report. No new GLB, native picture, gameplay pass
or measured performance result is claimed at this checkpoint.

The input is the completed FAUNA01 runtime/assets94b5 with tested QA9128 and
final documentation8644. Its final candidate05 original movie/report/27 images
remain immutable and durably saved. Lead reports this reviewed input integrated
in62e8; the new03 source is isolated in the Fauna branch.

## Why these changes

Direct inspection of the original native views left stylized angular shoulder
transitions, a bulbous face, simple ears, prominent eye beads and tall dark
hoof walls. The new authoring recipe blends the shoulder/withers more gradually,
fuses a narrowing nasal loft into the skin, builds thin closed cupped ears and
uses shallow inset iris/pupil/lid geometry against the actual final head mesh.
Pupils conform to actual iris triangles, with a small front offset and embedded
back. Ear roots and facial details retain head-weight attachment assertions.

The hoof's upper silhouette is lower and tapered while its16 bearing vertices
per foot remain exactly the same. This restriction protects the established
contact markers and authored ring observer. It does not solve the existing
position-IK/rigid-shin sole tilt; that later runtime problem is explicitly
queued under FAUNA-05 rather than concealed by a new sole shape.

## Material and cost decisions

The existing coat surface carries anatomically coherent pigment zones and a
vertex alpha tag for ear lining. The details surface tags iris/pupil vertices
with alpha0.5 to select a restrained eye response. All materials remain opaque;
the shaders do not assign ALPHA. There is no new texture, fur layer, noise loop,
surface or draw call by construction. Actual renderer costs remain unmeasured.

The finer voxel input is decimated to a fixed8000-triangle skin target. The
whole generator has an additive12000-triangle guard. The source estimate is
11110triangles; Blender's actual exported count, bytes, weights and bind
transforms are authoritative and still pending. Original validation remains
in place, with the new decoded-GLB checker enforcing the stricter package cap.

## Verification boundary

Pure source and coordinate checks cannot prove successful remeshing, all
attachment ray hits, shading, face character, skin contact or animation.
The next sequence is bounded authorized Blender generation, strict export and
provenance checks, a frozen actual asset, native import, same-camera posed
before/after pairs and the retained full-main/gait/drinking/refuge observers.
Every failed run stays in the evidence history. No existing tolerance or
observation duration is shortened for the new asset.

The pair observer uses the same Godot GLTFDocument import route for both exact
old and new GLBs and their actual shader text. Its independent posed scene
cannot stand in for ordinary gameplay, stream collision, animation or phone
performance. Godot's documented bake_mesh_from_current_skeleton_pose API, if
used for additional geometry diagnostics, stalls RenderingServer and is QA-only;
it is not added to production update loops or profile measurements.

Primary API references: [GLTFDocument4.6](https://docs.godotengine.org/en/4.6/classes/class_gltfdocument.html),
[MeshInstance3D4.6](https://docs.godotengine.org/en/4.6/classes/class_meshinstance3d.html),
[Skin4.6](https://docs.godotengine.org/en/4.6/classes/class_skin.html),
[glTF2.0 specification](https://registry.khronos.org/glTF/specs/2.0/glTF-2.0.html).

## Continuity and integration

FAUNA03 is primary; existing sparrow behavior/calls04 and herd hazards/refuge05
are explicitly queued after their preceding freezes. Poultry02 remains deferred.
The old central ledger is being refreshed by the lead; exact01 and03 evidence
must not be replaced by historical rows. No shared runtime, weather, nature,
save, LAN, export, signing, workflow or Terrain file is edited here.

No native task has launched for03, and source work does not grant one. The lead
reservation, actual peer release, a fresh explicit allocation and the full
command/cleanup bound must all be satisfied. The owner need not act or wake
under LR026. Physical-device and subjective art/audio acceptance remain honest
later limits, not permission requests.
