# LR-049 · Bounded offline activation at the two real Bogiston infill homes

Source checkpoint after cloud rollback. The Python projection and original roster checks below are reproducible; the normal Main native fixture has **not yet run on this head**. No gameplay acceptance, integrated deployment or signed build is claimed.

This pilot implements native local residents, not just labels. It is deliberately
limited to the physically present `bog_infill_01` and `bog_infill_02` from
[PR #40](https://github.com/Khayom1/orom-game/pull/40), and only the ten exact
p021/p022 identities in the current 159-identity reference roster. No one
from the 29 unplaced households is spawned. Nine other already-linked
households are not newly activated by this pilot. It does **not** claim
priority tasks, schools, jobs, voices or a persistent new save format.

## Design and limits

- `infill_household_registry.gd` is an explicit compiled projection of both
  placed households; Android need not include the entire authoring JSON.
  The offline Python fixture compares every copied field and exact home
  ownership against current source and rejects unplaced or changed records.
- Near presence is capped at **four capsules** (two per home, at most one
  new rig per 0.34-second reconciliation). Two disjoint paths in each
  property make a gentle indoor or porch walk and pauses. They do not use
  the only front doorway, existing roads, physics pass queues or car lanes.
  Rotation advances only once the player leaves the shared area; do not
  swap actors while they are being watched. All ten identity records and
  their private in-memory states stay distinct; no pretend offscreen travel.
- Uses [the reviewed appearance fit](https://github.com/Khayom1/orom-game/pull/39)
  at `97af218fc2efa9a3c702e2a41cf8bd8c6a38f832` and the existing motion API.
  Native body dimensions use the fit's actual stature. Skin motion and
  pose blending are existing API calls, not replacement rigs or audio.
  No extra device-performance, clothing diversity or full AI claim.
- The original 18 identities, existing near/far limits, LAN snapshot payloads
  and version-1 save are unchanged. This new separate pilot runs **only**
  when the existing session reports offline and the engine has no live
  peer. The session status signal immediately removes new collision
  bodies, including on host/join. It never opens a connection. Until this
  population has verified authority and replication, no LAN activation.
  Local movement resumes in the same process when physical support is safe;
  new route poses are not written to disk or retained across app restarts.
- Based on Godot 4.6 [direct-space query threading](https://docs.godotengine.org/en/4.6/tutorials/physics/ray-casting.html#accessing-space)
  and [CharacterBody3D](https://docs.godotengine.org/en/4.6/classes/class_characterbody3d.html):
  sample the actual home's floor/clearance in the physics callback, then
  let the ordinary capsule move with collisions rather than teleporting.

## Reproduce

Use the normal imported assets for the exact checked-out source, including
previously reviewed #39 sources; no new image/mesh is required for the pilot.

```sh
python3 -B -m unittest discover -s tests -p test_infill_household_registry.py
python3 -B -m unittest discover -s tests -p test_population_roster.py
godot --headless --fixed-fps 60 --path . --script res://qa/infill_household_activation_test.gd
```

The native test starts in the real Main scene and tests actual camera rays,
floor contacts and avatar motion. A later observer relocation checks
deactivation without claiming a long observed walk. Its LAN guard test
injects session status through the normal signal setter without real peers
or sockets. It does not establish replication. Native desktop evidence is
not proof of Galaxy A35 thermal behavior, sustained FPS, graphics quality,
signed APK provenance or broad LR-049 completion.
