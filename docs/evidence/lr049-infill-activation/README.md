# LR-049 · Bounded offline activation at the two real Bogiston infill homes

This pilot adds **native local residents**, not just labels. It is deliberately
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

## Exact isolated native evidence (2026-12-16)

Godot `4.6.3.stable.official.7d41c59c4`, Linux desktop headless at fixed
60 Hz. The first checkpoint run was **12/13** (exit 1). It showed real
presence and LAN suppression but failed the far-state aggregate. Its
observer was outside the tiny pilot's radius yet still inside the standard
rural residents' 250 m far radius. The aggregate failure did not identify
its failed subpredicate; it was not evidence of a second resident group
being fully unloaded. Kept here with log SHA-256
`ccf593011833053d861f83668d16681e7ee0b414d68995b86d48746a161ade01`.

The corrected scenario uses the actual starting-road observer, waits for
both the pilot and the unmodified original near-site stream to retire
there, and reports measured-position and v1 validation predicates separately.
No game source or old FAR constants changed between attempts.
`OROM_INFILL_ACTIVATION_OK`: **13/13** (exit 0, no script errors).

- Four native bodies: one hall and one porch lane per family, fitted and
  grounded, previously validated house geometry, actual Main camera rays.
  Four was also the observed peak; native rig join peaked at **9.164 ms** in
  this headless Linux scenario, not a phone-performance claim.
- Synthetic host/join signals clear physical collision immediately. Offline
  reactivation resumes measured positions. The far check observed **0** pilot
  bodies and **10** unchanged in-memory records; the original v1 state was
  valid. On return a different planned four appeared; no in-view substitution.
- Native village/rural validators preserved **18** legacy identities. Fresh
  offline projection checks **4/4** and original roster **18/18**.
  No Android run, live-network sync, new saved movement, voice or production
  change was performed.

| Exact input or receipt | SHA-256 |
|---|---|
| `game/rural_world.gd` | `0db084c2eb2b54ca7610ea487e25e665aac028b73ac47af62fe23c68ab400f06` |
| `game/infill_household_actor.gd` | `390bdb85128ebcbb39f199fb5ccd849eaf970b6d791a21bdbe02141e5daa3146` |
| `game/infill_household_registry.gd` | `50a8161dbee31f0ae66d253302ca8f5f2dbde91e98a37949e73cb9bc94303121` |
| `game/infill_household_stream.gd` | `b51f3cbfc66df87111d090a61c3a77b5b86a08f4f285f79808b4b2612bd64981` |
| `qa/infill_household_activation_test.gd` | `57960693cd20bae4992a1223fec7ecf2f255f382a0f248a0f99425dc7a0165d5` |
| Passing native log | `9f9bc5dca505276fff14160f0d9bab7c83361fe9ea809482920c180b67a227ed` |
