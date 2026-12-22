# Сокинон ва хонаводаҳои деҳа

`game/village_residents.gd` owns the inland households. It does not append actors
to the six-person beach ecosystem. `game/village_resident.gd` reuses its existing
CharacterBody capsule, gravity, collision walking, gradual facing, personal space,
stuck-route recovery, perception and exact seated arrival.

## People and homes

| Household | Residents | Home | Vehicle owner |
|---|---|---|---|
| family_01 | Наврӯз, Меҳрона | home_01 | Наврӯз |
| family_02 | Фарҳод, Ширин | home_02 | — |
| family_03 | Баҳром, Гулнора | home_03 | Баҳром |

These are six new authored adult identities using the existing licensed human
meshes and motion. They are not six newly captured faces or voice performers.
The two adults in each home share a household and prefer one another for quiet
conversation. Each has one assigned bed, an individual courage and sociability
profile, and bounded fatigue, social, wandering and home-comfort needs.

## Actual daily behaviour

The planner consumes the same active-time clock and weather conditions as the
beach. Daytime windows invite shared home/table time, walks, visiting the tea
area, standing phone use and home rest. Needs affect the choice and duration;
the person retains an existing reachable plan long enough to complete it.
Rain, strong wind or dense fog cause a return to the assigned home. At night,
the resident walks to their own bed edge and rests there.

Night rest is a supported **seated bed-edge pose**, not lying sleep. Existing
assets have no authored lying/sleep animation. No sleeping claim is inferred
from a state label, and the household system does not rotate a standing body
through a mattress or teleport it to a bed.

Every furniture activity begins after real arrival. The grid is sampled from
actual solid collisions and terrain slopes; its construction is spread over
physics frames. Door leaves are separate moving collision bodies and the
geometry's passage callback requests them to open. Final furniture approaches
use a capsule sweep and the existing precise movement solver. A free grid node
behind a sofa is rejected unless its connection to the actual foot marker is
clear. A small dynamic overlay uses the actual transformed vehicle collision
shapes, including doors, so people route around parked or moved cars. Old
vehicle cells are released when the car moves; the terrain/building grid is not
rebuilt for every decision. A chair or bed
reservation belongs to one resident; a player already near the seat blocks the
claim. A resident never takes another person's assigned bed. Busy furniture
causes waiting or selection of a different supported seat.

Family conversation requires both people to have arrived, stand or sit near
one another, and have a clear line of sight. Only this observed interaction
reduces social need and increases their bounded shared conversation memory.
Hearing a physical disturbance and seeing someone in personal space interrupt
calm plans. The ordinary explicit player interaction also checks range, line of
sight, actor state and speech cooldown.

Cars are owned in the settlement/fleet layer. This planner does not invent
driving trips, fuel use or purchases. Vehicle lending/access policy is separate
from the fact that a household owns a parked functional car. A locked owner's
`lending_offer()` exposes the explicit borrow action. `lending_response()` only
displays the authored response; it cannot unlock the car. ProductWorld validates
the request and owns the access change. Replica clients may expose this bounded
borrow request after range/line-of-sight checks; ordinary local conversations
remain unavailable while the host owns that resident's simulation.

## Audio and authored dialogue

Household introductions and home/weather facts are original Tajik text. New
lines without a matching recording report `voice_available=false` and remain
subtitles. Generic existing lines may reuse their actual offline synthetic
recordings only when the exact words fit the inland context. The code filters
beach-specific and named-person lines rather than giving a new resident an
unrelated voice introduction. The existing Meta MMS-TTS-TGK non-commercial
license still applies to reused speech; no new natural voices are claimed.

## Bounds, persistence and LAN

The initial population is fixed at six new residents and three homes. Decisions
use the existing staggered near/far cadence; distant characters retain physical
walking, with slower animation updates and a finite visual culling range.
There are no new per-resident viewports or internet services. Only selected
phone users create the existing lightweight shared-screen phone prop.

`user://OROM-village.json` stores bounded needs, relationships, visits and family
conversation counts. Writes use a temporary file and rename. This does not
overwrite beach dialogue memory or simulate time passing while the game is
closed. It is not a complete save of every object's position.

The host owns planning and physical movement. A versioned snapshot contains at
most six stable actor IDs, finite positions and velocities, known activities,
exclusive furniture claims and visible pose state. Clients stop local planning
and interpolate host motion. Unknown actors, invalid positions, duplicate
reservations and another person's bed claim are rejected. Replica sessions do
not overwrite the player's saved offline household memories.

Integration uses `setup(player, ground, settlement, climate, visuals=true)`,
`apply_conditions`, `owns`, `action_available`, `interact`, `notify_event`,
`role_changed`, `capture_state`, `receive_state`, `map_points` and `diagnostics`.
Root integration forwards footsteps, subtitles, weather and the LAN snapshot.

## Verification

The targeted `qa/village_life_test.gd` is responsible for collision walking,
doors, furniture arrival, exclusive assignments, weather/night changes, social
line of sight, bounded memory and network decoding. Only executed results are
reported in build evidence. Its complete native run passed **35 checks**
on Godot 4.6.3 using the actual settlement, doors and furniture on a flat test
pad: six indoor rain arrivals, six distinct assigned-bed arrivals, all thirteen
community-seat routes, a real family walk to the teahouse, a solid-wall social
occlusion test, dawn release, lending/authority boundaries, malformed snapshot
rejection and local-memory reload. A short-lived scene also verifies that an
unfinished incremental navigation build releases its physics query and shape;
the retained 15-check climate test exits cleanly when it closes the main scene
before navigation completes. Maximum sampled movement in the rain/night
arrival phases was **0.03347 m per physics step**. This fixture deliberately does
not establish the surrounding production terrain's quality or device speed.

`qa/village_life_capture.gd` uses the complete game scene and imported skinned
residents. It arranges the observer and weather/time, lets the people reach the
actual furniture through normal movement, then captures the sofa and bed-edge
contact. It does not assign resident positions or inject arrival states. These
visual results are recorded separately in `build/village-life-render.json`.
The executed full-scene render passed **11 checks** and saved three 1280×720
views. It waits for the actual authored idle and blend to settle, measures the
pelvis and foot bones, and checks the pelvis against the assigned mattress
footprint. Inspection found and corrected an initial 29cm gap between the bed
approach marker and the authored seated pelvis; all six collision routes were
rerun afterward. The first failed render remains separate evidence, not a
successful result. The final views show actual sofa and bed-edge contact with
the indoor observer correctly suppressing outdoor rain particles.
Neither headless simulation nor a Linux render is a Samsung Galaxy A35
performance result.
