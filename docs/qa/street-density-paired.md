# Civilian traffic: independent Solo density observation

A configurable ceiling is not proof that the player meets more moving cars. An observer enters the real title menu via touch, chooses Solo, then, for this diagnostic only, is placed once at a real road and the simulation clock set once. The game itself creates and moves cars. The observer pans using ordinary look input without repositioning any traffic. This records **traffic bodies actually moving** (over 0.012 m per physics tick, within 150 m) and, separately, how many of those intersect the gameplay camera frustum. In-frustum is not a pixel/line-of-sight test. The native desktop engine runs without a renderer; no phone FPS or graphics result is implied.

Three sites × four times × 1,440 frames per build. Roadside sites are a Panj junction (3049, 5505), a western Yozgand street (-435, 435), and the mapped trunk road at 3,600 m. The times (09:25, 13:00, 17:05, 03:35) and sites are identical in both builds. The village and city sites were chosen for nearby motor routes on the existing map. This is a repeatable comparison, not a random sample or claim of uniform activity everywhere. The actor settled roughly 3.76 m from the initial trunk setup point on the road shoulder in both builds.

| Measured result | Code 30 | Candidate |
|---|---:|---:|
| Near moving car-frames over all nine daytime windows | 12,209 | 18,741 |
| Moving car-frames in camera frustum over same windows | 3,327 | 5,071 |
| Most simultaneously moving in Panj in these windows | 2 | 3 |
| Most simultaneously moving in western Yozgand in these windows | 1 | 2 |
| Most simultaneously moving on the trunk at 17:05 | 1 | 2 |
| Peak traffic cars in high detail across these windows | 1 | 1 |

At 09:25 no car passed the trunk sample in either short window; the road isn't filled everywhere at every minute. Western Yozgand's 17:05 panning window had *less* in-frustum motion (270 to zero car-frames) despite more nearby moving car-frames (373 to 789). All three 03:35 windows matched; 1 moving car near the sampled Panj junction, none near the other two observers at that time. No observed nearby pop or traffic-car footprint interpenetration in either set of 17,280 frames. The four owned vehicles retained their identities. This covers civilian local and regional traffic only, not a guarantee for every prop/person/vehicle, Android device or multiplayer.

Godot 4.6.3 with fresh user data per window; run all three zones with all four minute values:

```sh
godot --headless --single-threaded-scene --fixed-fps 60 --script res://qa/world_traffic/observed_density.gd -- --android-safe-profile --zone=panj --minute=780
```

The raw paired measurements, base APK identity and candidate runtime file hashes are in `street-density-paired.json`. No QA scripts belong in the Android APK.
