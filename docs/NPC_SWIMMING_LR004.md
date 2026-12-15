# NPC and remote swimming — LR-004

Beach guests and the inherited household/rural NPC controller now use the
shared `SwimMotion` model. The controller obtains the world's local water
surface and true bed through its actual Player provider; explicit fixture
providers are supported, and a simple observer falls back to RuralLayout.
Nonfinite or nonnumeric water is dry. An upright actor's real supported feet
can override terrain beneath a rock or deck; an overhead bridge does not
replace the water bed.

The existing shallow channels remain wading water. Swimming uses real
CharacterBody buoyancy and collision, with a hip-centred inclined capsule.
The same evaluated heading and pitch drive the imported skin and collision
shape, including turns. Dry walkers keep their previous animation LOD;
swimming and its short blend evaluate the pose each physics tick so their
inclined collider cannot run ahead of the visible body.

Nearby swimming audio and ripples now follow evaluated hand strokes at the
actual local surface. Moving and idle strokes can emit contacts when a free
hand crosses the stroke contact phase within the bounded surface reach. Deep
water no longer emits distance footsteps from an underwater feet origin.
Dry and shallow-water footsteps retain their distance cadence and listener
culling.

## Network behavior

Remote player and beach-guest replicas advance only their bounded pose blend
from the authoritative swim flag and velocity. They never independently
integrate buoyancy, position or velocity. Their capsule is aligned after the
imported skeleton is evaluated. A dry snapshot clears the remaining tilt.
Beach replicas may reproduce the local cosmetic stroke response from that
evaluated pose without sending extra packets or running AI.

The existing protocol and fields are retained. While swimming, the player
publishes the evaluated torso heading in the existing `yaw` field. This fixes
third-person lateral swimming: the camera may look forward while the body
faces the travel direction. Ordinary non-swim pose behavior is unchanged.

## Verification

`qa/npc_swimming_test.gd` passes **27 native checks**. Its disclosed elevated
basin contains a real static floor, actual NPC route movement, the imported
skin and native collision. It also exercises the replica APIs without claiming
that those isolated calls are a socket test.

| Observed result | Measurement |
| --- | --- |
| Water surface / true bed in the staged basin | 20 m / 17 m |
| Moving NPC head above the local water | 0.153 m |
| Idle treading head above the water | 0.186 m |
| Maximum capsule/skin centre discrepancy during actual NPC turn | 0.000001912 m |
| Moving stroke hand/surface gaps | 0.019–0.068 m |
| Idle stroke hand/surface gap | 0.182 m |
| Shallow water | 0.421 m; physically supported wading |
| Native replica contact | Real ray reaches the inclined end beyond the upright footprint; the contact disappears after the dry snapshot |

The retained residents gate passed all **16 checks**, including the actual
deep-water route, floating head clearance, all six rain-shelter arrivals,
physical doors, night behavior and resumed daytime activity. This run preceded
the final hand-event-only hunk; its source record also preserves a concurrent
CharacterVisual grip edit instead of claiming one exact final source snapshot.

The expanded `tools/test_product_lan.py` subsequently passed **61 checks**
(host 28, client 33) using two complete native production scenes and real ENet
sockets. All original 51 checks remain. The client uses real movement input
after a disclosed shoreline placement, enters swimming, changes its travel
direction while leaving camera yaw unchanged, stops to tread and disconnects.
The host sees the actual swim heading and matching inclined skin/collider.
Both processes exit 0 with no Godot errors. Their source fingerprints are
unchanged throughout the run. Observed runner wall time was 28.14 seconds,
which is a test duration, not device performance.

The first focused fixture's wet-footstep assertion failed because its listener
was outside the unchanged 14 m event radius. That log is retained; only the
disclosed observer position was corrected. No production radius or assertion
was loosened. An initial reserved-keyword parse failure is also retained.

Commands with the pinned Godot 4.6.3 engine:

```sh
godot --headless --path . --fixed-fps 60 --script res://qa/npc_swimming_test.gd
godot --headless --path . --script res://qa/residents_test.gd
python3 tools/test_product_lan.py --godot godot
```

Markers are `OROM_NPC_SWIMMING_OK`, `OROM_RESIDENTS_OK` and
`OROM_PRODUCT_LAN_OK`. Reports are `build/npc-swimming.json`,
`build/residents.json`, and `build/product-lan/`. Local source/hash records and
retained failures are in `build/swim-review/`.

These checks establish native physical behavior and local socket replication.
They do not establish physical Android Wi-Fi, Galaxy A35 performance or
subjective NPC animation/audio quality from compilation alone. The parent
LR-004 work separately captures and inspects actual Player swimming views.
