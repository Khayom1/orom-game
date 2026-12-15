# FAUNA-03 — close goat anatomy and opaque materials

## Actual mesh02 export validated — 2026-12-15 17:49 UTC

**State: VALIDATED_ASSET_FREEZE / ORIGINAL_IMPORT_NATIVE_CONTACT_ART_PENDING.**
The corrected source was really baked, not patched into a binary. Source used:
`f7d6af845ab64a60bf9af1a365d4e8f477bb5e0a`, generator SHA256
`a5ceea90004057bc550dc3c363ea4cdf22373cba87b8bb65a0672c5625ba0855`.
LEAD-FAUNA-018 / Quality022 PR2comment7744266356 authorized this one generation.
Actual start17:46:35.335758Z, child reaped/own group gone17:46:43.957679Z,
controller end17:46:44.062226Z, exit0, no timeout/cancel/kill. Release was reported
immediately in PR2comment7744320592 / PR4comment7744321130; no subsequent engine.

| Actual artifact | Bytes | SHA256 |
| --- | ---: | --- |
| goat.glb | 432784 | `d076d4f2072a6c32d0f3935b93c7a3fac8bf697f3b2a88449026a433d5b03036` |
| manifest.json | 4370 | `f8ce988e31946397f1d3a5ddd026a39520bdf530b28dd466b918ef6d9c55e658` |
| true new-bake provenance.json | 1638 | `e2d410b5d8109cf8a49b9fef049342e118e153e2625c3477e66898e34fe28aa8` |
| generation receipt | recorded externally | `b2e9ffcf4633810188af7ba1e4d38d3a0c5ff0a53d24519f8d962f3e3ef8ac04` |
| raw Blender log | 3481 | `404dc975b9ff38ea93a88d933af8da4966053b6c11f56f36c6a9eb40b9f8b1fa` |

### Actual source-bound validation

- Strict decoded geometry PASS, receipt
  `b1ea6a58a5892844275f37f31649305fcfcdc2877f10d115b8e6c503a42d1153`.
  Actual11326 triangles,5967 indexed vertices,15 bones,two OPAQUE surfaces.
  All17 exported node records,named rest/local/global/inverse binds and all64
  unique bearing points remain exact relative to the immutable9128 reference.
  Four original sole anchors and original muzzle marker also remain exact.
- Candidate-only material semantics **14/14 PASS**, receipt
  `d5ca0092a96c3cc6d679addabcdc31941714e76c947b2ae99c014ae2f3a280c5`.
  Both actual COLOR_0 are normalized U16 VEC4; no RGBA component exceeds0..1.
  Each ear retains64 outer,6 core and14 transition vertices. Each eye retains
  89 iris and98 pupil tags; alpha0.5000076295 is the actual U16 representation
  of the authored0.5, checked against half one quantization step plus1e-7.
  Both surfaces stay opaque; material alpha tags are not transparency.
- Original rural_fauna_assets write-manifest and check commands both passed
  against the actual new bake and its true current source. The preserved run
  after/provenance.json intentionally remains the prior snapshot; the separate
  mesh02-true-provenance.json records the subsequently generated genuine proof.
- Only the reviewed new GLB hash is added beside the immutable reference hash
  in the capture/turn bearing allowlists. Reverse-diff equality proves every
  original scenario,observer/contact formula,timing and tolerance unchanged.
  The rejected mesh01 hash is not admitted.

The raw exporter log still includes its optional unavailable-Draco-library ERROR;
the produced GLB has ordinary uncompressed accessors. It is not a clean-log claim.
Mesh01 material RED, all before/after/raw/config records and old sources are
preserved. No acceptance test was weakened to hide that failed first export.
The original pose/contact/muzzle report remains limited: rest skin-to-muzzle
closest distance6.636086→7.649745mm, with no new dynamic acceptance threshold.

### Import and runtime work still required

The original cache still refers to the old asset; no native/import/art process
has run for mesh02. The committed one-shot import controller is SHA256
`24808136847d03aca9fbd97839fc7cd6d5ca6211d334e1dfb775ae63c7d3b63f`.
Root read its full source and dependencies; AST/compile passed. It executes only
original `godot --headless --path . --editor --import`, once, with180s child and
30s own-group cleanup, exact committed source/pinned engine/fresh GO/full210s
remaining. It preserves raw goat/remap/sole SCN/MD5 before/after, emits actual
release immediately, then checks real source/destination MD5. It does not run
configure_imports, a second import, bake, renderer, retry or gameplay gate.

Next: separately authorized original import;20 paired posed views/40 original
PNGs; original native fauna/world/motion/turn and related retained gates; full
original main gait/slope/drink/refuge/streaming capture with80 refuge frames.
Controllers keep original bounds, prior raw outputs and explicit failures.
Native parse/skin/contact, mouth/nostril/shoulder/hoof art, listening, physical
A35 and combined Android/LAN acceptance remain open. No source16 shipping change.

After this valid asset/source publication and explicit ACK, LEAD-FAUNA-017 permits
04 source work in a separate checkout while03 retains first native priority.
The licensed sparrow/rig,six states,seven IDs and current wire remain immutable;
shared adapters are proposals only.05 waits for04 freeze;02poultry stays deferred.
LIVE927041ed/LR001–028 was freshly read immediately before the actual bake.
LR026 requires no immediate owner action. No paid service,new external session,
shared edit,merge,force push,duplicate fullCI or deletion of old evidence.

External current evidence: `/home/agent/orom-fauna-03-evidence/`. A durable complete
03 packet follows native/art work. Frozen01 final Library packet and original
source16 recovery remain intact. No actual session stop is announced here.

## Preserved historical preparation and first-run rejection

The dated records below describe previous checkpoints. Current actual mesh02 results above supersede their pending-generation state.

## Mesh02 source freeze preparation — 2026-12-15 17:41 UTC

Published predecessor63e0bf602a718ba9d1f273105effeed97553c415 preserves the
rejected actual mesh01. The next recipe is SHA256
`a5ceea90004057bc550dc3c363ea4cdf22373cba87b8bb65a0672c5625ba0855`.
It retains the opaque RGBA/pigment corrections below and makes one additional
anatomy repair:23 uniformly spaced mouth anchors replace five coarse chords,
with the same x endpoints±0.045m, central0, y1.035m,0.8mm inset,2.2/2.5mm
radii,six sides and head weighting. No other geometry,rest/bind,sole,muzzle
contact marker or runtime changed. Expected total11326 triangles,not yet baked.

Read-only evaluation of the actual mesh01 head's19 triangle-plane envelope
breakpoints bounds maximum additional centreline inset21.720→1.152mm.
Twenty-three is the smallest tested symmetric odd grid under1.5mm extra inset;
216 triangles are added. This is a geometric source justification, not visual
acceptance: a sampled front centroid remains2.105mm inside along Z because
the tube spans curved skin in Y. Nostril protrusion also requires native review.
Analysis report SHA256
`a1aaeabb1015eace616b3424eefb057bbc8b015f55d2f6d7894a789edd4a2652`;
breakpoint report `00bfaad31fe5d06daf0495588747e5b99e8b5f705987099f9f33df1e3c8e1462`.
Source AST/compile and complete minimal diff were reviewed. No second bake,
import,render,native contact pass or current-provenance acceptance is claimed.
The mesh01 artifact and its true old-recipe provenance remain untouched.

LEAD-FAUNA-017 was fully read and ACKed in PR2comment7744128929. After a valid03
asset/source freeze and explicit activation ACK,04 source work may proceed in a
separate checkout with immutable sparrow/rig,six states,seven IDs,current wire.
03 import/native/art keeps first priority;05 remains queued. Quality020 and the
actual release/newGO protocol apply; generation015 is over and is not reusable.
LIVE927041ed/LR001–028 was read unchanged at this checkpoint. No owner action.

## Actual mesh01 and corrected export recipe — 2026-12-15 17:34:30 UTC

**State: MESH01_MATERIAL_REJECTED / CORRECTED_SOURCE_READY / REBUILD_AND_NATIVE_PENDING.**
This checkpoint deliberately retains the actual rejected mesh01 GLB/manifest and its
true old-recipe provenance alongside a corrected authoring recipe. Current provenance
is therefore intentionally stale until a newly authorized real bake; no current
asset/provenance/native/art acceptance is claimed.

- Actual source used by mesh01: `0c1e94578ddb6d82777eeb6ea08017df55a66a0e`.
- Explicit GO: LEAD-FAUNA-015, PR2 comment7743731753; prior Terrain release7743697744.
- Actual Blender start17:28:54.716865Z; confirmed own-group end17:29:01.148108Z,
  exit0, no timeout/cancel; full180s child+30s cleanup unchanged.
- Terminal release: PR2 comment7743802465 / PR4 comment7743802930. No further engine
  is running or authorized from that released interval; no automatic retry.
- Actual GLB:11110 triangles,448408 bytes,15bones,2opaque surfaces,
  SHA256 `efefc2f57c2bbc9f0912e369c22f7647477ec999442f6c313c4bd7631aed43ca`.
- Generation receipt SHA256 `770b4f7cc965567ae8824f7fb109cf93d4f8ae281054025fc43c516e9483a03a`.
- Root decoded geometry contract PASS, receipt
  `ec0450b6eb764b3c7faebc98aa01e92619350e77802a47389a3303c7315b604f`:
  exact named rest/global/inverse binds, all64 unique indexed lower-bone bearing
  points unchanged. Independent binary inspection agrees, including no extensions
  anywhere and ordinary uncompressed JSON/BIN accessors.
- The log retains optional Draco-library-unavailable ERROR. Uncompressed export
  succeeded; the log is not described as clean. Original raw logs remain intact.
- Report-only muzzle/skin closest distance6.636086→7.649745mm; dynamic drinking
  contact must still be reviewed. No existing contact threshold changed.

**Concrete material failure:** both exported COLOR_0 accessors were VEC3, making
alpha implicitly1. Ear-lining alpha0/gradient and iris/pupil alpha0.5 tags were lost.
Fourteen coat RGB components on seven vertices reached1.166616559. The separate
candidate-only semantic check produced14 checks/7 failures (exit1), receipt
`13e70289a02f880dab3a9ed8df2f617426c279f32e4b8fce061def74d246f8cb`.
Geometry PASS cannot accept missing new material behavior. Mesh01 is not admitted
to the native bearing allowlists and will not be treated as final03 art.

Installed Blender4.3.2 exporter source proves the cause: a material-linked vertex
color route removes alpha for OPAQUE; its explicit ACTIVE route without that node
connection retains RGBA. Corrected generator SHA
`c4b620d115a89d4d7ec39bb6561ec20f141f92de9cd957ac199f10a6cc9752b1`
keeps white opaque materials, original roughness, explicit active/render Coat,
ACTIVE export/no extra sets, bounded overlapping muzzle pigment, and final VEC4/
OPAQUE assertions. Geometry helpers, anatomy/rest/bind/sole/anchor construction
are unchanged. This fix has only source/AST validation, not a second Blender run.
No transparent authoring, binary substitution or skipped acceptance was used.

## Runtime proof and preservation prepared

Actual old imported-cache calibration passed, receipt
`48c1c6b59a9f37053f59d86360b4e1239ee1200485f04220bfe00958b1ab20ae`.
After actual mesh01 generation, the same guard correctly rejected its stale
source_md5, receipt `8ce4bbc9742a097c3b208a4a5205c13270a1ee3ebd16cfad1093e956f2cb5c78`.
A separately authorized original Godot import is necessary before native gameplay.
The read-only guard binds rawGLB/remap/soleSCN/MD5 bytes and both actual MD5 values;
it neither performs nor invents an import.

The committed source now includes cancellation-aware, source/window-pinned posed
and original-single-gate controllers, plus a full-main outer controller and cache/
material semantic guards. The original native fixture argv/markers/bounds and JSON
check rows remain intact. Prior fixed reports are copied and hash-verified before
clearing, fresh originals archived, and prior files restored only after actual group
release. Failed release or I/O remains failed with an immediate printed receipt.
Original full-main360s outer/600s inner plus30s cleanup; posed180/210/215s; original
single-gate90/120/150s plus35s remaining-slot reserve. No shortened80-frame refuge,
weakened gameplay gate, native invocation or new test-suite pass is claimed.

## Remaining delivery

Publish this exact source and obtain a fresh generation-only GO for mesh02 with
full180+30s. Then require actual geometry and candidate material semantic PASS,
regenerate provenance from the true new bake, bind its digest to retained native
observers, and freeze the actual product. Request separate original import,
20posed pairs/40PNGs, original native contact/world gates and complete original
main gait/slope/drink/refuge/streaming recording. Art, native parse/skin/contact,
physical A35, listening and combined Android/LAN acceptance remain open.

All first-run before/after/config/log/proof files remain under
`/home/agent/orom-fauna-03-evidence/fauna03-generate-mesh01`; no old evidence,
archive, cache, failed output or source was deleted. The source stays on the own
Fauna branch/DraftPR4, with skip-ci commits and no shared file, merge, paid service
or external session. Frozen01 sources/evidence remain immutable and integrated
only as separately reported by the lead. Source16 shipping is unchanged.

LEAD-FAUNA-014 and complete requirements ledger
`71aa25abbd21f449a1a93c40c3ab4d65bed539fb` were read, replacing the older31b9
ledger as current context. LIVE `927041ed070b1f0076b25ac9eaf17a165b9e87ee`
was freshly read before generation and includes LR001–028. FAUNA03 stays primary;
FAUNA04/05 are assigned and queued, bird/model/shared source unedited. Immutable
sparrow toe/bill measurements and exact shared-adapter proposals are read-only
preparation, not04 implementation. Poultry02 remains deferred. **LR026: no
immediate owner action.** A dated GitHub end notice is still required before an
actual session stop; no stop is announced here.

## Historical pre-generation rationale at0c1

The following preparation notes describe the earlier checkpoint; actual results and the rejected first export above take precedence.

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

The additive `tools/fauna_quality_mesh_contract.py` now decodes the GLB's
actual dense indexed attributes and composes the exported node hierarchy. Its
immutable reference is read directly from Git9128 and checked against the
known asset SHA. Named local/global transforms and inverse binds compare
exactly, independently of node/joint ordering. The64 unique bottom points
must be actually indexed, each rigidly weighted to its retained lower bone.
Both material routes stay OPAQUE, including the author alpha tags.

Seventeen focused in-memory checks passed in8.120seconds, including deliberate
changes to geometry, weights, binds, hierarchy, opacity, indices, unsupported
data and budgets. The unchanged reference also passed the CLI at9640triangles,
395492bytes and16points per foot. This is validation of the checker against
the frozen input, not acceptance of the unbuilt new asset. The old export's
RGB values above1.0 are reported openly; no silent clamp or general Khronos
conformance claim is made. Its nearest rest-skinned coat point is6.636mm from
the muzzle marker; the candidate distance will be reported without introducing
an arbitrary new pass threshold.

The native turn observer also refuses an unknown model digest before using
its authored ring recipe. A new digest may be admitted only after the exported
geometry/rig comparison passes. Its original64-frame motion observations,
contact bounds, callbacks and checks remain unchanged; this is an additive
asset-binding guard.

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

## Prepared commands and bounds

`tools/fauna_quality_generate.py` pins the Blender file hash and exact Git HEAD,
preserves the three asset files before and after the run, and launches the
generator with factory startup, two threads and an explicit Python exception
exit code. Its180s child and30s cleanup budgets must fit the assigned UTC
window. No version/import/native command executes during `--prepare-only`.
Generation success remains `generated_unvalidated`; root runs original and
additive asset checks after actual engine release and publishes the real asset.

`tools/fauna_quality_surface_render.py` then snapshots the exact old/new model
and shader triples into a fresh external evidence directory. Its180s native,
210s wrapper and215s slot requirement preserve a bounded cleanup margin. It
rejects uncommitted/changed required source and incomplete/mismatched evidence,
and checks original PNG identities and40 unique expected files. Backend,
adapter, import settings, lights, camera, palette, rest pose and optional bake
limits are recorded. Only direct original image review can judge anatomy.

Both controllers require caller-supplied coordination references, but those
strings are not permission. The operator must first read explicit lead GO and
actual preceding release. An elapsed clock or prepared command never starts
work automatically. No complete source/cache clone or shipping branch changes
are needed for these tools.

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
