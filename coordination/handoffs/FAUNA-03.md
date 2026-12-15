# FAUNA-03 — working handoff, NOT READY FOR PRODUCT INTEGRATION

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
