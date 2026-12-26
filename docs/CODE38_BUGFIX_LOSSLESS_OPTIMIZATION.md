# Code38: save, input, camera and lossless CPU work

## Corrected behavior

- Deferred Solo cars remain the same owned identity. Reordering one after
  Continue validates its preserved condition before delivery, restores the
  condition and beam setting, then consumes only the successfully delivered
  pending row. A refused order preserves the checkpoint. Capture records
  the actual live transform in preference to a stale copy. A rotating
  restore cursor allows another valid parked car to load when the previous
  nearby space is blocked. Legacy original parking IDs and the two visitor
  car IDs are recognized for saved-world restore, not added to the order UI.
- Private vehicle Android touch gestures commit only when the same
  qualified car and seat still occupy the contextual icon at release.
  Drag-off, cancellation, focus change and identity change cancel the tap.
  Desktop keyboard activation stays direct.
- The driver camera honors vertical inversion, and shared-taxi camera
  drag is converted from pixels to radians using the existing sensitivity
  and vehicle scale. Taxi boarding requires an ordinary standing grounded
  player; on alighting the foot camera pivot is synchronized immediately.
- A held Solo phone is pocketed when entering the swimming state, rather
  than retaining an inaccessible phone while the HUD hides the phone icon.
- The ten named regional taxi drivers use the same 05:40–19:10 service
  window in the resident calendar. Off-shift duty is home/rest; a real
  late service retains its own lease until it can safely return. The old
  classroom turnover test now correctly expects empty schools on weekends.

## Lossless native optimization

The Panj access deck now conservatively bins the original projected road
triangles into 8 m cells, maintaining original insertion order and the exact
old barycentric tests, including their edge tolerance. The unindexed path
remains available as a fallback. No geometry, height formula, material,
shadow setting, LOD threshold, texture or render resolution changes.

Native Godot replay over **8,709** real triangle interiors, edges, tolerance
points and surrounding samples yielded **zero support-height mismatches**.
Projected triangle tests fell from 769,791 to 84,308 (89.05% fewer). Four
sequential repeats on the same cloud engine gave unindexed 1.835/1.544/1.234/
1.809 seconds vs indexed 0.303/0.236/0.249/0.213 seconds. This is CPU work
for the tested support lookup, not an FPS or GPU speed claim. The road-grade
regression also measured 3,999 real samples, zero bad samples and 0.01622 m
maximum physics gap.

Native driver wheels and NPC support checks now reuse their synchronous
physics ray query object instead of allocating new parameter objects and
exclude arrays at each wheel or support sample. They use exactly the same ray
origins, ends, masks, self exclusion, ordering, thresholds and collision
queries. A four-wheel 60 Hz driven chassis avoids about 240 such query
parameter allocations per second by construction; this is an allocation
count, not a measured whole-game memory or frame-time saving. Taxi trajectory
evaluation also reuses the exact same interpolated center point rather than
looking it up twice.

## Verification

All desktop tests use isolated test save directories. The following narrow
native outcomes passed on this batch or during its development:

| Check | Result |
| --- | --- |
| Panj spatial index / exact support | 4/4 |
| Panj actual road grade | 3,999 samples, 0 bad |
| Original new Solo save / Continue | 4/4 + 6/6 (baseline) |
| Deferred order actual save / separate process Continue / fair restore | 5/5 + 10/10 |
| Delivery geometry and preserved condition | 27/27 |
| Native ordered car, phone and inverted driver camera | 33/33 |
| Contextual touch identity including cancelled car tap | 102/102 |
| Phone focus and mounted swim-state transition | 20/20 |
| Native regional taxi boarding, passenger camera, exit and travel | 22/22 |
| Regional driver pace and paired physical cars (ray cache) | 11/11, 80.74/62.82 km/h, no contact |
| Taxi calendar and driver rest | 200/200 |
| Classroom turnover, including weekends | 266/266 |
| Native braking/wheel lock | exit zero, minimum running RPM 1675.39 |

The private phone-water test exercises a mounted session's state transition;
it is not a separate proof of natural water locomotion. The actual
Solo save tests do not touch the user's handset save. No Android APK is
built, no private media is added, and no claim is made about GPU rendering,
battery, thermal behavior, physical touch hardware or achieved Galaxy A35
FPS. Desktop WebRTC is unavailable; the batch tests Solo behavior only.
