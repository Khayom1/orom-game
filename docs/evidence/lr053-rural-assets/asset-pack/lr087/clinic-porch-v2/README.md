# LR-097 · Суман · clinic porch witness and collision revision

Source-only successor to the [original fictional Suman package](../clinic/) at
[`8e6b7fef`](https://github.com/Khayom1/orom-game/commit/8e6b7fefacc2710a685c742ac873347f978f840e).
No real site, personal data, healthcare record, placement, native behavior,
or published build is asserted.

## What to install

Keep the unchanged near/far GLBs and original local axes (metres, +Y up, +Z
front, original ground origin). Replace `clinic.json` with
[clinic-proxies-v2.json](clinic-proxies-v2.json); do not load both. Preserve
all other 18 fixed proxies and the original floor, porch and ramp. One set of
**21 fixed boxes** persists across LODs. Do not apply two sets, mesh collision,
or a second transform. Doors are still parked open, not movable.

The old proxy used the shallow front fascia's **2.506 m** bottom across the
whole covered porch, creating an invisible low ceiling. Both pinned binary
LODs instead contain three closed common solids:

| Component | True visual underside | V2 proxy underside |
| --- | ---: | ---: |
| Main porch soffit | 2.9900 m | 2.9899 m |
| Upper roof slab | 3.1250 m | 3.1249 m |
| Finite front fascia | 2.5060 m | 2.5059 m |

A 0.1 mm geometric enclosure is applied to each physical face; it is not a
native physics margin. The fascia extends only across Z 5.4875–5.5725 m, not the
whole porch. The real lintel stays in the original contract. Cosmetic glyphs
and thin trim are not new colliders. Both original 2-primitive GLBs and their
identical embedded 512×128 glyph atlas are byte-unchanged.

## Source witness, not a native trial

- **14 continuous segments:** from the supported ramp at Z 8.39 m through
  the entrance to a public waiting turn, then reception and back. The 0.29 m
  radius, 1.74 m stock capsule is contained by a conservative swept cylinder.
  Both near-visible geometry and the fixed boxes retain at least **265 mm**
  additional horizontal clearance on that route. The axis through the
  entrance also permits centers shifted up to ±0.45 m, with **140 mm** extra
  beyond the wider envelope.
- Actual shell/porch support boxes and ramp faces were decoded, validated and
  checked continuously over the horizontal swept footprint, plus 33 support
  samples and nine unobstructed portal rays per LOD. The staged ramp start
  keeps 20 mm of mathematical toe reserve. External ground beyond the toe
  is not part of this asset and has not been chosen.
- The dry-launch model uses the exact pinned capsule, 5.7 m/s impulse,
  18 m/s² gravity and 60 Hz stock ticks. Centered porch free-flight top
  reaches **2.910 m**, so the stock 2.506 m proxy caused false head contact
  while the 2.990 m mesh stays clear. The actual front fascia and entry
  lintel retain modeled contact at **tick 7**; the waiting witness remains
  unobstructed. These are stationary analytic source cases, not Godot or
  device observations. Travel, off-axis jumps and collision recovery still
  need native checks.
- Far omits seating and reception detail even though its aperture is open.
  Keep near on occupancy, approach, any view or upcoming view into the room,
  or uncertainty. If the required near cannot be delivered, defer the site.
  Never toggle collision with visual LOD. Candidate LOD timing, memory and
  draw overhead are not measured here.

## Reproduce

Python 3.10+ standard library; no network, frontend, Godot or APK. Invoke
from this directory with the pinned stock assets and movement files:

```sh
python3 -I -B verify_clinic.py --stock ../clinic --motion ../../../../../..
# Or reproduce in a fresh destination:
python3 -I -B verify_clinic.py --stock ../clinic --motion ../../../../../.. --emit /tmp/suman-porch-replay
```

The motion root supplies the immutable `game/player.gd` and `project.godot`
blobs. See [clinic-route-evidence.json](clinic-route-evidence.json). Ten
negative controls reject a stale, missing or duplicated canopy, a blocked
portal, a waiting-room intrusion, an approach too close to the desk, a
changed ramp and leaving the source toe.

J1 still owns real terrain fit, ramp seams and capsule support, bidirectional
input, moving or off-center jumps, collision masks, camera, NPC pathing,
native LOD and handset cost. Roll back by deferring this slice and retaining
the last accepted world baseline, never by enabling the original inaccurate
roof box at a live entrance. No placement or APK is authorized here.
