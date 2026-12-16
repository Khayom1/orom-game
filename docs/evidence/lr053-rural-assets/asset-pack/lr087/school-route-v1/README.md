# LR-093 · МАКТАБ · swept classroom route and desk coverage

Asset-only handoff for the original fictional school at
[`fa4ccb34`](https://github.com/Khayom1/orom-game/commit/fa4ccb34e8e3119e671ca9023009a531e2d39a64).
Do not infer a placement, real premises, accessibility rating, or gameplay test.
The [near and far shells](../school/) remain unchanged.

## Pairing and minimal correction

Use [school-proxies-v2.json](school-proxies-v2.json) **instead of**
`school.json`; never install both. Keep its +Y-up, +Z-front, metre-based
unit transform and retain just one 23-proxy set at visual LOD boundaries.
The two decorative door leaves are parked at the exact authored hinges.
There is no moving-door contract. Do not animate either leaf using its
parked proxy or turn the visual meshes into collision.

The old four desk rows end at Z = −1.785 m on the classroom side.
All four actual GLB groups reach **−1.7875 m**, leaving 2.5 mm of tabletop
outside the old boxes. The verifier locates all **12 table tops, 12 benches
and 1,104 desk-bank triangles** in the near binary. Adjust only four Z extents
to **[−1.7876, +2.2751] m**, a 0.1 mm enclosure allowance at both ends.
All X/Y extents, other 19 proxies, doors, exterior, draw calls and original
geometry stay unchanged. The old deficit did not block the centered route;
this fixes source collision coverage, not a measured native obstruction.

## Actual source checks

The 13-segment route goes from a **fully supported gallery center at
Z = +4.03 m**, through the doorway and aisle to Z = −2.78 m, moves around
a small stop-and-turn loop, then returns along the same entrance. The
0.29 m radius, 1.74 m upright capsule is contained in a conservative cylinder;
each entire continuous segment is checked against authored proxies and
the bounds of decoded triangles. The geometry deck covers this whole route.
Its visual floor step is 1 mm; physics support remains y=0.

| Geometry witness | Verified source result |
| --- | --- |
| Near binary, complete turn and return | ≥320 mm modeled extra horizontal clearance |
| Corrected fixed proxies, same route | 300 mm extra at the limiting turn |
| Forward/reverse axis centers within X ±0.48 m | 45 mm extra beyond the 1.54 m swept envelope, near and proxies |
| Real deck reserve at the supported start | 10 mm beyond the capsule disk |
| Aperture sight probes on each mesh | 9/9 through the parked entrance |
| Expected invalid substitutes and routes | 8/8 refused |

Keep near whenever an actor, camera, any view of the room or parked leaves,
arrival soon, or uncertain visibility requires it. Far omits all desks and
both leaf meshes even though the doorway is open. Treat 100/130 projected
pixels as trial thresholds when all near overrides are false; neither is
a validated performance threshold. Do not toggle collision with LOD,
and defer a site if required near cannot be supplied.

The pinned dry model uses the capsule above, 5.7 m/s launch, 18 m/s²
gravity and 60 physics ticks/s. The held gallery and classroom jump
witnesses model no overhead contact: standing top plus discrete free rise
is **2.690 m**. At Z=2.55 m and Z=2.73 m the existing 2.395 m lintel proxy
caps the dummy rise on modeled tick 9. Both LODs contain the complete closed
lintel, and near also contains the lower closed wood trim. These checks
are source witnesses, not engine behavior, camera or a generic jump policy.
No ceiling or sign proxy change is justified by these four stations.

## Verify before native adoption

Run with Python 3.10+ stdlib; no game runtime, network, or generated downloads.

```sh
python3 -I -B verify_school.py --stock ../school --motion ../../../../../..
# Optionally produce the two byte-identical files into a new directory:
python3 -I -B verify_school.py --stock ../school --motion ../../../../../.. --emit /tmp/orom-school-route-replay
```

The motion root must supply the exact historical `game/player.gd` and
`project.godot` Git blobs listed in the [receipt](route-evidence.json);
revalidate on player or project changes. The external y=0 site connection at
+4.35 m is **not certified**: the visible deck ends at +4.33 m and the original
foundation proxy extends the final 20 mm. J1 must verify terrain support
across that join, actual physics margins, normal player/NPC and camera
traversal, moving/jumping at the lintel, native LOD transitions and any
device timings. Preserve the parked pose until a separate tested animation
and collision contract exists. No site, scene, build or release change here.
