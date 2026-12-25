# School transportation: actual six-seat Sprinter service

Scope: stock Solo RegionalRoadTraffic owns one named school Sprinter service
using the existing mercedes_sprinter_near/far.scn asset. It is independent
of the 10 general intertown sedan taxis. No new car model, extra HUD controls,
APK, new child, fabricated role-specific resident or change to household car
ownership. Multiplayer/physical Android are not asserted by this Solo QA.
The local-school walking timetable and the rest of the Panj pupils retain
their normal school/transport logic; one body can carry exactly six pupils,
not the entire 24-child morning class.

## Runtime

An actual existing non-owner adult, p020_n02, performs the school service;
the two roster minibus workers were already committed to another taxi or a
private car trip, so neither is duplicated. Existing named Panj morning
pupils p019_n03, p016_n05, family_03_n02, p018_n05, p017_n03 and p017_n04
each get their own measured rear seat. Siblings retain the same trip.
The real bus controller exposes claims_resident(id) for the general
taxi dispatcher to avoid duplicate leases. Its 05:40–06:20 reservation is
conditional on a ready route/source, actual available driver, weekday and
pending run; it is not a permanent exclusion. Integrate together with the
general taxi dispatcher's agreed dynamic controller eligibility check and
rear-seat selection (separate cooperating change). The sedan registry's
original manifest is preserved.

The existing source cabin has six rear seats (three rows), 0.48m cushions
whose top is 0.99m, actual floor top 0.73m and roof 2.539m. The children
are articulated real roster rigs, parented rigidly to the actual chassis.
No child can occupy sedan front slot zero; unknown ages are conservative.

Pickup at 06:20, scheduled departure at 06:50, Panj bell at 07:45, return
after actual dismissal. Game calendar uses one real second per game minute.
Only outside the observation/streaming bubble does the school bus cursor
consume a plausible 22-game-minute journey; all observed actual vehicle
motion uses the original collision sweeps, full measured hull, four axle
support, acceleration and braking. Far pedestrian budget reflects the
compressed clock, clamped before the warm boundary. Watching or blocking
an entire trip can make it late rather than magically speed the physical
vehicle up. The logical clock progresses even when visibility precludes
materialization; warm admission precedes observation and a watched terminal
does not physically alight invisible passengers.

Dedicated bus berths are separate from sedan berths: home slot -1, Panj
slot 3 (optional town-slot override preserves default sedan geometry).
Panj queue follows the actual western sidewalk; the authored sparse
path (-16,-19) to (-15.9,-19.9) to (-21.9,-42) was derived from native static
collision, avoiding existing furniture; no obstacle/collision removal.
Only a real boarding adds an identity to the vehicle. Missed rides hand
actual visible walkers back to normal residents without claiming arrival.
After school return, the same children hand off to their actual home gate;
claims, seats and driver finish. One-time mid-class session recovery uses
current legitimate class records, not invented previous rides.

## Native evidence (Godot 4.6.3)

Scoped actual production Solo scene, with selected latest source blobs
verified against 128f849825e2cdaaaeb12afb9be6f61e64891bb2, actual vehicle
mesh and recovered original character assets; route-corridor support probe
used the same surveyed geometry with prior caching implementation (latest
cache-only diff independently inspected; no geometry-coordinate change).
The controlled diagnostic advances the normal market clock and uses
offscreen path cursors exactly as production, temporarily isolating other
traffic scheduling during the bus test. It additionally moves only the
observer through the warm envelope and witnesses native chassis movement;
it is **not** a continuous 14km rendered drive or handset FPS benchmark.

- 1,938/1,938 native seat policy/cabin checks, 159 real roster identities
  and six actual rear articulated seats. Pelvis at 1.075m, feet at 0.83m,
  heads 1.53–1.63m, below actual roof. Rigid roll/translation attachment.
- 51/51 isolated actual reservation method checks: weekday reservation,
  weekend and unavailable-driver fallback, expired run,
  actual ledger and no missing-profile exclusion.
- 14,005.52m roundtrip (6,489.57m outbound, remainder return).
  3,786 broad-highway poses within 3.60m full corner envelope; two
  falsely classified village rank poses (four corners) independently
  passed actual full-footprint physics and axle tests. 881 additional
  non-highway stations passed static full 2.427×2.399×5.91m Sprinter hull
  and four real axles; no unresolved physical obstacle. Separate berth
  spacings 8.400m and 15.610m.
- Native actual static footway grid: 4,435 clear / 425 blocked cells.
  24 real queue-to-door/gate route segments sampled at <=0.18m, all clear
  (six queue locations x=-15.6876, z=-11.8745 to -14.9745 in Panj local).
- Tuned-clock controlled native roundtrip observed actual schedule:
  pickup 06:20, leave 06:50, town arrival 07:12, six pupils before
  class; return 12:42, home road arrival 13:04, all six home 13:11.
  Prior-class recovery return also exercised. 18 actual boardings,
  12 homecomings across these two days, zero late, empty ledger/claims.
- Both body admissions at observation offset 218m with visible=false,
  zero mount rejections, full motion 8.004m outbound / 8.051m inbound
  and six actual seated meshes each; same native body during each
  observed segment, no visible spawn. Controlled physical blocker caused
  0.804m advance, speed zero, clearance true; removal allowed same
  vehicle to resume. No claim that a blocked real physical lane can be
  driven through.
- Final reservation/attendance-claim correction tested independently
  after the full roundtrip (no route or motion change).

Reproduce in an isolated test user-data directory; never against a player save:
 
    godot --headless --path . --script qa/world_traffic/school_minibus_seat_policy.gd
    godot --headless --path . --script qa/world_traffic/school_minibus_reservation_policy.gd
    godot --headless --path . --script qa/world_traffic/school_minibus_footway.gd
    godot --headless --path . --script qa/world_traffic/school_minibus_roundtrip.gd

Unrelated desktop missing WebRTC extension and resource UID fallback
warnings are recorded in raw logs. No APK or A35 result claimed.
