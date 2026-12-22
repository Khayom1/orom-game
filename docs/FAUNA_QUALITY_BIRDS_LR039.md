# LR-039 · Playable shore sparrows

## What the player can do

Approach a driver's door near the guesthouse, get in, and sound the horn
near the flock. The driver disturbs nearby sparrows even when playback
is muted. Distant birds hear less. Individual birds can alert neighbours
without causing an infinite alarm chain. A startled bird must negotiate
obstacles before lifting off, turn in flight, and settle onto real support.
Two-foot contact and bill contact matter for feeding and drinking.

## Baseline and scope

Both signed build 16 **source** `1cefb799ad4b6519b02ead0aded31d546c5cdf31`
and integration `d5629e836913caed12db935b06205746406b8134` already wire
seven beach sparrows (living_world) and four pasture goat records
(rural_fauna) through Main. Goats materialize near observers. These are
not eleven new animals, and this change does not introduce new species.
Inspection of source is not an installation test.

The original tracks remain intact: #4 (shared base), #8 (birds), #9
(goats). This slice ports the sparrow controller, three helpers and four
native tests from [bird continuation](https://github.com/Khayom1/orom-game/tree/fe80c4a809811c6d53f3b10929e4263e5b066794).
The helpers and those four tests retain their original Git blob IDs.
No launcher from a different integration tree is required. No alternate
goat model, new media, new dependency, service, save field or packet type.
The existing licensed sparrow and bird calls are reused.

The vehicle signal only originates on the authoritative horn path.
ProductWorld connects each car to bird perception, not human alarm memory.
LivingWorld preserves event kind, distance attenuation and single-hop
alarm calls. SharedObjects supplies only fresh known host observations,
rejects malformed targets, advances replica flight phase and short-arc yaw,
and clears targets on disconnect. Replicas cannot make local AI decisions.

## Native evidence, not an APK certification

Godot 4.6.3 official, Linux headless, sequential runs, isolated user-data
directory. After importing the project, from its root (replace `godot`
with the matching executable):

```sh
mkdir -p build
for gate in flight feeding senses; do
  godot --headless --path . --script "res://qa/fauna_quality_bird_${gate}_test.gd" -- --fauna-quality-run=lr039review
done
godot --headless --path . --script res://qa/living_world_test.gd
godot --headless --path . --script res://qa/fauna_quality_bird_contact_test.gd -- --bird-contact-output=res://build/fauna-quality-bird-contact-lr039review.json
godot --headless --path . --script res://qa/fauna_quality_bird_world_test.gd
```

No fixed FPS for the feeding test: real-time windows are intentional.
Report hashes below identify local observations, not deterministic expected
time traces. Game source stayed fixed within each phase.

- **A** (bird.gd SHA-256 `94894d240adbe30d33f6cf985eaf3ee09c4101964a046a97af0e1bf4da86ecfc`):
  flight 18/18, feeding 26/26, senses 54/54, living world 32/32.
  Contact **35/37**, failing on an oblique slope and after relocation.
- **B** (bird.gd SHA-256 `58bbe3b91641733d2d184c86e7d9c7e9a3d5bb5c010918e47da45130d957a0de`):
  **contact 50/50**, **Main world 16/16**. The contact assertions were
  unchanged; passing the earlier cases reached additional rail checks.
  Phase A passes are not re-labelled as Phase B runs.

Phase A's elevated bird could remain 9.6 mm above the required root height.
The swept envelope for simultaneous tilt and descent intercepted the
inclined ground. Stationary elevated birds now rotate in checked steps
of at most 0.030 radians before checked descent. After relocation the old
bank's cached support and feeding samples are discarded, rather than
lifting the bird from the new bank. Snapshot pose rebase remains separate.
The retained slope in B had root y 0.200977892 m vs support 0.200977889 m.
No contact tolerance was relaxed.

The Main gate stages one existing sparrow at shore x=7, z=9.5 and the
player beside a real door. It uses camera targeting, context entry,
a real driver seat and the game horn action. Four fleet connections;
the observed event travelled 5.86188 m with perceived strength 0.67434.
After 72 physics frames the bird was flying 2.52923 m above its starting
height. Non-driver and replica horn attempts did not emit. The gate also
injects local peer samples to test adapter behaviour, **not** two ENet peers.

| Phase / local JSON | Checks passed | SHA-256 |
|---|---:|---|
| A / fauna-quality-bird-contact-lr039a.json | 35/37 | `cf0b20b4dec1b02ab92535fe183cc4fa2e9ddecf21870214ecc14e5deac216d2` |
| B / fauna-quality-bird-contact-lr039b.json | 50/50 | `6bd3f9dc77c670d854c548a69dc04a8388c2fc60118fc6359c6af7f4bec062c9` |
| A / fauna-quality-bird-feeding-lr039a.json | 26/26 | `fd501dc3201bd87422afbfcd45ff5c193e74dac491b9630b17006a4d0ce9eb6c` |
| A / fauna-quality-bird-flight-lr039a.json | 18/18 | `e070005f89eaab5870275e926297a5711d5e6697887bf1d6312a1dde596350c8` |
| A / fauna-quality-bird-senses-lr039a.json | 54/54 | `5fe9d304271c1b684ff4193c369f3816502c835125408ddd57328993a96f4477` |
| B / fauna-quality-bird-world.json | 16/16 | `71fd4fa91c5a79be24f14606a1135893c55e5c0ec7fa7221f661577fef92ceb6` |
| A / living-world.json | 32/32 | `f1bb3d8ccc6859365fb663498d01f27dccddfe204ca4bc8e770b32b1360dacce` |

Still open: full combined final-source regression, actual two-peer play,
visual review of transitions and perches, audible mix, and A35 frame,
memory, battery and heat measurements. No claim of distance-simulation
savings. No build, signing, merge or release is implied by this slice.
