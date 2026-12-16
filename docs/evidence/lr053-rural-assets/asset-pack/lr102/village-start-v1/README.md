# OROM LR-098 village naming and new-game start (LR-102 isolated candidate)

**Disposition: isolated source candidate only; no integration/activation.** Exact publicly readable historical draft #90 head `b4b69a392ca76e466fcdce5cdce02d6bed38a5a1`, tree `c22088d6472efbd1a9651ac522fd330dc6aa524b`. LR-102 authorizes disjoint work; J1 background writers, private assembled tree, and the sole native-engine verification lease have not been cleared. This is not those sources, an engine run, an Android check, or a release. No changes were made to a Git ref, active J1 work, game saves, scene, main menu, networking, audio, APK, or household/placement data.

| Existing world identity | Display name | Existing phone marker | Existing persisted door identity |
|---|---|---|---|
| `sarband` | Ёҳғанд | `village` | `village_doors`, unchanged array |
| `bogiston` | Чикал | `bogiston` | `rural_world.doors.bogiston`, rural slot 0 |
| `chashmasor` | Дебланд | `chashmasor` | `rural_world.doors.chashmasor`, rural slot 1 |

The owner's separately written **ёзғанд** is provisionally read as the first existing village, not a second spelling for runtime IDs and not a fourth village. No locations moved. The map keeps its original point and path IDs; the phone services and map labels, settlements' service labels, unchanged service/dialogue name data flow, farm marker, and three existing physical service sign nodes share the new display names. The named shore/district, music title, recordings, home names and vehicle badge are separate existing things and were not renamed. The physical sign uses the same Label3D, not new scene/geometry/colliders: exact village on the first line, shorter service name on the second. Native Tajik glyph rendering/visibility is open.

An explicit **New** can place the fresh offline player only in a verified empty chosen slot, after a static source-backed point at **(-8.75, 6.50, 154.00) m** yields a matching native shore terrain ray and a clear enlarged capsule. The nominal feet position is **(-8.75, 6.56, 154.00) m**; the native candidate adds 60 mm to the actual accepted ray height (nominal 6.50 m, tolerance ±20 mm), with stock movement, camera, and controls left to their owners. The legacy default slot has priority; all existing/default or numbered primary, backup, interrupted or rejected artifacts survive. When the outer menu chooses a distinct new slot, only the canonical numbered slots `OROM-world-v2-slot-01.save` through `08.save` are accepted by this seam. A directory must explicitly enumerate successfully, show its navigation witnesses, and agree with exact metadata; reserved aliases/links/directories and unsupported entries block the gate. No file is opened for payload access, written, moved, or removed by the adapter. **Continue** delegates stock WorldCheckpoint verification and position restore only for a safe exact selected slot. A legacy default with resident-sidecar data is held, not treated as empty or silently continued with missing NPC relationships. LAN host, connecting guest, and connected guest do not enter this solo start, inspect local slots, or get teleported by this candidate.

The managed boot contract separately disables `LivingWorld` and `VillageResidents` standalone sidecar I/O **before their nodes attach or run setup**, in every managed role. Old global resident files are left untouched. Stock v2 preserves dialogue and household memory but not the separate LivingWorld NPC relationship values. A fully compatible production persistence path for those values still requires a verified handoff; the candidate's source-level route does not certify long-run gameplay continuity.

## Contents

- `game/village_identity.gd`: exact name registry and display strings, no persistence aliases.
- `game/village_start_policy.gd`: pure intent/role/slot and evidence decisions, source-pinned pose.
- `game/village_start_adapter.gd`: guarded one-shot boot seam. Nothing in #90 or this folder automatically calls it.
- `handoff/labels-only.patch`, `presentation-transforms.json`: four exact historical presentation-only changes. Patch is inert until separately authorized and applied by the owning integrator; no `game/main.gd` or `WorldSave` diff.
- `handoff/contract.json`, `stock-source-lock.json`, `evidence.json`: source/owner/runtime scope, 38 exact historical Git blobs, and replay evidence. Review gate details in `handoff/INTEGRATION.md`.
- `verify_village_candidate.py`, `verify_spawn_geometry.py`: reproducible standard-library host tests. Stock files in peer's separate immutable source staging directory, not in this handoff. A new reviewer can use any read-only checkout/extraction of the exact #90 paths in the lock without mounting or editing J1's workspace.

## Replay

From this directory, run:

```sh
python3 -I -B verify_village_candidate.py --stock ../stock
python3 -I -B verify_village_candidate.py --stock ../stock --emit-patch
```

The first command requires the exact historical Git blobs and exact patch; compare stdout with `handoff/evidence.json`. The second regenerates the four-file presentation-only patch. Normal output is `PASS_ISOLATED_SOURCE_NATIVE_HOLD`. Native file I/O, J1 duplicate resolution, model compilation in Godot, device performance, scene/menu wiring, and live multiplayer are not declared passed. The host harness interprets the actual narrow scalar policy and safe directory classification with opaque fixtures; it does not deserialize a Godot Variant or pretend a synthetic file is a genuine save. Geometry comes from pinned settlement artwork collision placement and the actual triangulated procedural legacy shore, not from a flat occupied-space assumption. Existing roads outside the legacy approach are connected as a source graph only, not a native trip.
