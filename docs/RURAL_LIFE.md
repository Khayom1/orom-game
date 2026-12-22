# Rural households and services

The rural expansion adds twelve **adult** simulation identities to the six
beach guests and six existing Sarband residents. They reuse the existing
licensed skinned character models. No new recorded voice, child model, lying
sleep animation or general-purpose generative intelligence is claimed.

| Site | Household | Residents | Main roles |
| --- | --- | --- | --- |
| Боғистон | `bog_family_01` | Рустам, Мавлуда | Baker, village shopkeeper |
| Боғистон | `bog_family_02` | Саид, Зебо | Garden, household garden |
| Боғистон | `bog_family_03` | Азиз, Мадина | Garden, finite pickup delivery, household garden |
| Чашмасор | `cha_family_01` | Сомон, Нигина | Workshop, teahouse |
| Чашмасор | `cha_family_02` | Юсуф, Ситора | Garden, household garden |
| Чашмасор | `cha_family_03` | Ҷамшед, Фирӯза | Garden, household garden |

## One identity through near and far simulation

`rural_profiles.gd` fixes identity, household, relative, job and model assignment.
`rural_anchors.gd` supplies pure metre coordinates for the same physical entry,
gate, garden, service counter, chair and bed-edge markers as `Settlement`.
The native population test compares these positions with the actual generated
buildings and performs a full-capsule sweep along each logical graph edge.

`RuralLife` keeps twelve bounded records regardless of view distance. The
physical representation becomes eligible within 225m of a supplied observer or
resident; it is removed only beyond 250m. Hysteresis prevents repeated rebuilding
at one boundary. Site geometry must be fully built and its ground collision
ready before a body activates. Within each near site, `RuralResidents` uses the
same real capsule, AStar collision grid, door opening, crowd avoidance and exact
seat approach as the existing household implementation. A saved doorway pose
requests the real door and waits for a clear capsule before resuming physics.

Beyond that distance, position advances along a route at walking speed in
0.5-second simulation steps. Up to four steps execute per frame and excess time
remains queued. There is no OS-clock catch-up when the game is closed and no jump
to a scheduled destination. Near/far transitions preserve actual position,
remaining route, furniture claim, hunger, fatigue, social needs and memory.
Far simulation is a logical model: it does not claim invisible full rigid-body
physics, detailed hand animation or acoustic simulation. Near avatars keep the
existing78m visual cull and animation cadence.

## Home, food, work and weather

Every adult has one different assigned bed-edge marker. Night rest uses the
actual authored sitting pose, supported at the mattress edge. It is **not a
lying or sleeping animation**. Rain, strong wind and thick fog choose indoor
shelter. Meals require actual seated arrival and a finite home pantry portion;
walking toward a chair cannot consume food or count as rest. A shared home
sitting room can reduce social need and increase bounded family affinity.
A line-of-sight test applies in the physical representation. The far equivalent
requires both relatives at the same sitting-room class, avoiding conversations
through the partition between separate bedrooms.

The bakery advertises 06:30–16:30 and the workshop/teahouse 09:00–17:30. An open
clock window is insufficient: a matching employee must really have arrived at
its assigned work position. A staff meal, shelter or conversation can therefore
make the service temporarily unavailable. Bakery bread and teahouse portions
have finite stock/capacity and bounded daily production. Garden work can
replenish a finite household pantry. This is a small authored household economy,
not a mission, payment or grinding loop. The workplace animation currently uses
existing standing/idle motion; it does not claim a new kneading, tool-repair or
cooking performance.

Rest has a separate recovery threshold. An employee who has already committed
to resting continues until fatigue falls sufficiently for the walk back to
work. This prevents repeatedly turning home halfway through the commute.
Reusing the same chair for another meal establishes a new arrival time; an old
chair visit cannot bypass the eight-second seated food-consumption interval.

Explicit counter use validates actor reach and a real unobstructed ray. Bread
becomes a bounded carried portion in the in-world phone, with an explicit eat
action. Repeated input is limited by a per-inventory courtesy interval. A guest
has a separate profile inventory; one guest cannot consume the host's or another
guest's portion. Tea is a recorded service interaction, without a new held-cup
or drinking animation. There is no invented vehicle repair or damage statistic.

## Conversation and memory

New names, family facts, jobs and service replies are authored Tajik subtitles.
They are not passed off as recordings by twelve distinct people. Generic
licensed clips remain available through the inherited household dialogue only
where their existing words fit. The previous121 synthetic Tajik clips retain
their separate noncommercial licensing restriction.

The host's local encounter/relationship history is separate from up to16
peer-profile histories. Each private history is bounded to the twelve known
actors and eight recent entries. A conversation with a LAN visitor turns toward
that actual observer using a weak reference. If the observer is removed, the
original local-observer fallback remains safe. Private histories and inventories
are saved with that host's world but are absent from broadcast world snapshots.
Joining another host preserves the local offline history and restores it when
returning to that world.

## A finite owner delivery

`RuralDelivery` schedules only the physically loaded Bogiston pickup and its
actual owner, Азиз. It first requests a real walking approach. The existing
`RuralDriver` then owns the walk, door/seat transition, tyre-force steering,
braking and supported exit. Its trip is bounded to the graded local village
loop; this is not a claim of general autonomous cross-country driving.

A completed trip is required before any delivery can proceed. The owner then
walks to the rear gate, opens it, satisfies the actual cargo-access checks and
removes one finite flour cargo entry. Removing it changes the visible cargo and
vehicle mass. A shared original cloth sack follows the actual carried quantity;
both hands use the existing skinned IK, with bounded near-view animation work.
The subsequent walking handoff credits the bakery only upon real
arrival at an open staffed counter, with reserved stock capacity. A cancelled,
blocked or restored interrupted drive cannot earn stock. The initial finite
cargo is seeded once and saved; empty trucks are not replenished every frame.
The rear gate closes after the owner has walked away. If employees are absent,
the owner keeps the actual carried goods and may rest at home, then walks back
when a real employee returns. The director does not grant stock during that
wait.

The complete native delivery gate has fourteen checks. It runs the real
197.80m first circuit and a later 176.42m circuit from the unloading pad, without
inventing a turn-around or refilling cargo. Two twenty-kilogram crates leave the
manifest and eight bounded stock units arrive through two actual handoffs. In
the measured second cycle, staff home meals, recovery and return walking delay
the handoff until simulation time 438.13 seconds. This is simulation time, not
wall-clock runtime or a frame-rate claim. The fixture stages a clear morning
and advances its day number between the two cycles; it does not claim two
complete 24-minute day/night simulations. The same gate restores an interrupted
moving-trip checkpoint, checks a single owner body and requires a supported
exit with no delivery credit.

The six-check `rural_life_capture.gd` gate runs the assembled main scene and
photographs actual arrived staff and a real walking handoff. Its 1280×720
inspection views retain the full skinned person and the remaining cargo. The
measured wrist-to-grip gaps were 1.90cm and 1.99cm; the carried visual clears
within the bounded normal update/blend after its stock handoff. Observer,
camera and morning clock are staged, and a reached pose freezes only during
each photograph. No resident position or cargo quantity is staged. The local
91.206-second wall runtime is Compatibility/llvmpipe evidence, not an A35 result.
The sack remains visibly faceted original mobile geometry and uses procedural
hand support rather than a new authored lifting or unloading animation.

Active trips retain their actor, home geometry and relevant road collision.
Trusted replica state only attaches the known owner to the known pickup and
disables its capsule while seated; ProductWorld owns fleet-seat reconciliation.
A saved seated owner remains at the saved stopped car. Recovery brakes and uses
the ordinary supported exit instead of moving the resident home. A warm world
restore must wait for an active controller to cancel and become idle before
replacing the car or resident representation.

## Storage, validation and tests

The assembled game uses one atomic `WorldSave` checkpoint. The module also has a
bounded standalone `FileAccess.store_var(...,false)` path for isolated QA;
`get_var(false)` forbids object deserialization. Position, identity, state,
route length, food, private-profile count and memory ranges are validated before
replacing live records. WorldSave additionally validates the saved driver,
vehicle ID, seat and measured position together. Malformed snapshots are
rejected atomically.

The public LAN representation includes all twelve stable residents, even when
far from the host's camera, and bounded service stock. A client cannot run its
own authoritative work, production, private encounter mutation or service grant.
Host RPCs derive a stable peer profile from the authenticated connection and
validate the real actor/observer rather than accepting a client-supplied owner.

The population gate `qa/rural_life_test.gd` passes forty-one checks, including
all 79 logical graph edges swept with a real physical capsule. Other relevant
native gates are `qa/rural_delivery_test.gd`, the retained
`qa/village_life_test.gd`, the original guest/crowd regressions, the real driver
lifecycle/streamed-road gates and `qa/rural_life_capture.gd`. Rendered skinned-body
evidence and full-main two-peer LAN evidence are required separately. Native
headless/llvmpipe results are not
Galaxy A35 hardware performance or acoustic-quality evidence.
