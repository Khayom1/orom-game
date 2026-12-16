# LR-106 · Ёҳғанд: two housing proposals, offline review only

[Open the housing diagram](review/yoqand-preview.svg). It shows the actual frozen near and far mesh triangles as an offline z-buffered diagram, with separate plan views of the two gate/paving/bed routes. It is **not Godot footage or an import test**. No home, collision, label, map pin or provider exists in the game from this package.

| Proposed home | Confirmed plan center (m) | Actual gate in the source plan (m) | People / beds |
|---|---:|---:|---:|
| Хонаи Саломат · `sar_home_p011` | (−25, 6.574, 154) | (−18.70, 6.55, 153.95) | 3 / 3 |
| Хонаи Гулрухсор · `sar_home_p013` | (+25, 6.574, 154) | (+18.00, 6.55, 154.52) | 3 / 3 |

The exact v1/v2 geometry and roster linkage stay unchanged. West lot X [−31.20, −18.76], Z [148.20, 159.80] and shoulder link X [−18.80, −13.55], Z [153.28, 154.62]; east lot X [18.06, 31.90], Z [147.25, 160.75] and shoulder link X [13.55, 18.10], Z [153.85, 155.19]. The prior independent geometric review ran 5,304 bidirectional source intervals. This display replays mesh/plan identity and does not claim a new sweep, regenerated geometry, mobile performance, coverage of other sites, or native living-world validation. It does not alter Чикал, the three existing Ёҳғанд homes, the teahouse, physical roads, internal `sarband` IDs, roster, NPC schedules, any site conflict status, any stock or shared runtime, or save state.

## What v3 removes

The v2 preparation path could assign its accepted state after synchronous child-order revocation. The visibility call could also return acceptance after a synchronous revoke, show pins despite a hidden ancestor, or stop checking the lease on a pausable host. On the exact official Godot source, SoftBody3D inherits MeshInstance3D rather than CollisionObject3D, and starts with collision layer/mask 1. A broad imported-node class check could therefore miss an active body. Those are verified defects in the prior held source, not runtime experiments on the user's game.

**V3 does not replace the held node with another preview node.** There is no GDScript, scene, mountable resource, profile interface, live map API, callback, lease poll, visibility latch, collision object, export or project change. Zero new colliders is stricter than configuring a known body to layer/mask 0. The plain Python renderer accepts only the six exact opaque static GLBs as finite numeric arrays. It does not use Godot or load a cached PackedScene. The published diagram is a closed SVG with four literal PNG rasters and inert markings. Marker coordinates in it are plan annotations, not a runtime map provider. A manual future import of evidence is not approved by this package. The machine-readable evidence allowlist has **zero game/project paths**.

Default/Continue, LAN, live role and old profile are out of scope. Stock can store a previously legal pose inside either future wall: (−25, 6.50, 159.69) or (+25, 6.50, 147.36). These are derived source counterexamples, not reads of any actual file. Actual adoption needs a separately authorized and reviewed native fit/role/lease check, exact safe visuals and geometry links, and save compatibility without displacing a valid old pose. See [contract.json](handoff/contract.json).

## Portable replay

```sh
python3 -I -B verify_preview.py
python3 -I -O -B verify_preview.py
python3 -I -B verify_preview.py --emit-svg
```

The first two print [the same receipt](handoff/evidence.json) to stdout. The third prints the exact [offline diagram](review/yoqand-preview.svg) to stdout, after replaying the verification; none writes a project, user path, or cached resource. The frozen dependencies are the prior housing/peer reference receipts, read-only public #90 reference source, two existing threshold/CC0 template directories, and exact official source blobs already present in the review workspace. No original binary/model/engine file is copied into this release. The remaining hold is native scene, actual physics/player or NPC interactions, dynamic doors, save coverage, usability and shipping activation.
