# LR-044 / LR-039 — Where are the animals?

**Review candidate, not a delivered Android fix.** 2026-12-16 UTC. Base:
`integration/orom-jarvis-lr040-review` at `6fab2c41fd92c2dfb62b8e462f5e6ff7fa7d2f21`,
tree `33e2263ced32985c9b7975277c0be6fd22a8a8fc`. Keeps #17 (sparrows)
and all four individually saved goats. Does not assume #9 was shipped or
alter its proposed herd/navigation work. No signing, releases, world geometry,
physics masks, quality settings, source-export presets or save format changes.

## Where to look

- Аз ҷои оғози бозӣ ба кӯл нигаред. Ду мурғобӣ назди соҳил шино мекунанд.
- Барои дидани бузҳо дар телефони бозӣ **Харита → Бузҳо**-ро пахш кунед.
  Бо роҳи водӣ то гардиши чарогоҳ равед. Назди чарогоҳ **Бузҳо**-ро боз
  пахш кунед, то ҷойи ҷории рама намоён шавад. Ҳангоми паноҳ бурдани
  бузҳо самти паноҳгоҳ нишон дода мешавад.

The signed reference (source `1cefb799ad4b6519b02ead0aded31d546c5cdf31`,
ARM64 code 16, artifact 16883639785, SHA256
`6500525412914af9fd29e523c77872142275a533bb189ab1bf9e364b8596239f`)
already carried imported sparrow/goat scenes, textures and runtime scripts per
the lead's archive inventory. This does **not** establish successful rendering
on the reporting phone. The concrete discoverability gap: the first goat is
1,421.94 m from the start, outside both the initial map (~69 m horizontal /
95 m vertical half-extent) and the 64 m terrain-ready herd activation range.
At district zoom the pasture labels are suppressed. The previously available
beach, lodge and vehicle buttons did not offer a pasture route.

This change adds a contextual map target rather than teleporting or cloning
goats. It fits the full road graph initially, then fits live herd records on
another tap near the pasture. The player still has to travel. It also brings
two original domestic waterfowl into the cold-start beach view, distinct
from the seven sparrows. Small swimmers are nonblocking, using steering
avoidance, not new player colliders. Their positions follow the lake's
displacement equations; the head and body tilt independently to feed, with
sparse close ripple sounds on the existing voice budget. They do not claim
or take a player splash slot. The pair is ambient, not an addition to the
saved herd. It steers on the host at ≤10 Hz near observers, rests beyond 56 m,
has a 48 m mesh cutoff and introduces no dedicated audio player, helper RPC
or online dependency. Guests only animate validated host samples.

## Measured native evidence

Isolated home, imported assets, Godot 4.6.3.stable.official.7d41c59c4, Linux
headless. The Main test uses inspection to disable automatic disk and sound
side effects. No replacement world, camera, fauna manager, terrain or
movement code. Reproduce with the prepared project and a writable build/:

```sh
godot --headless --audio-driver Dummy --fixed-fps 30 --path . --script res://qa/playable_fauna_test.gd
godot --headless --resolution 1280x720 --audio-driver Dummy --path . --script res://qa/phone_map_gesture_test.gd
godot --headless --resolution 1280x720 --audio-driver Dummy --path . --script res://qa/phone_map_redraw_test.gd -- --candidate
```

- Main: **16/16**. At spawn (0, 0.853, 8) five of seven existing sparrows
  and both new swimmers had clear physics rays from the real active camera.
  The swimmers' projected mesh bounds were 23.78×14.39 and 24.19×14.14
  logical pixels at 1280×720. This is a projection/physics proxy, **not**
  GPU rasterization or a claim that these were the owner's observed pixels.
- The initial art attempt exceeded its test budget (2,040 > 1,800 triangles).
  Reduced subdivisions of fine markings only. Final pair: 1,768 triangles,
  four opaque surfaces. W moved the player from z=8 to −2.429; the ducks
  swam/dabbled and accelerated away (1.68 m/s peak; 3.81 m min separation).
- Optional packed host value: 40 serialized bytes excluding the field name
  and packet framing. Missing legacy sample suppressed independent guest
  steering. A malformed second row did not partly replace the accepted pair.
  This was the real shared-state adapter with staged role, not network traffic.
- Actual handset projections and touches selected a 17-point road route
  (1,761.73 m). One disclosed **player-only** checkpoint loaded the approach
  on that road (331.9, 76.70, 1335.5). Four physical goats were present
  after 19 physics ticks from restore; lake simulation slept. W then covered
  46.53 m in 1,187 ticks (~19.8 s at 60 Hz); four grounded 15-bone rigs,
  two clear sight lines. A second tap fitted all current records at zoom 10.
  This does not claim the full 1.76 km road was driven.
- Phone tests: 22/22 gesture checks (74/74 routed inputs), 9/9 map redraw
  checks at explicit 1280×720 launch. The first gesture launch with default
  headless size and fixed FPS failed five pan/anchor checks (17/22); the
  immediate explicit-resolution launch without fixed FPS passed unchanged.
  These two runs alone do not isolate which launch setting caused the difference.
- SHA256 of the three passing native logs, in command order:
  `f38667e05d8638114d7f1bc8d079c561d9aa85bddfa9348d0a332f915858d4f7`,
  `22feb63a9cc4231971813de5f876b22c01b3d91cd812ae417323bc5bb3210294`,
  `db928c85e86d5294a7bb563fc531d524ae44e6a3f460b1ee3987876165d26338`.

The Android all-resources preset includes the production preload chain
Main → ProductWorld → SharedObjects → ShoreDucks → DuckArt, and excludes QA.
Still required: verify the combined exported package, render at normal
camera distance (the test writes user://fauna-*.png on a real display),
check live peer behavior and listen to the shoreline. Then validate the
next authorized signed APK on physical hardware, including frame time,
long walks, weather and save/resume. No APK, A35, FPS or visual sign-off here.

## Source notes

Consulted 2026-12-16: [Godot contributors, SurfaceTool](https://docs.godotengine.org/en/4.6/tutorials/3d/procedural_geometry/surfacetool.html)
for indexed geometry and attribute ordering, [Camera3D](https://docs.godotengine.org/en/4.6/classes/class_camera3d.html)
for world-to-screen checks and [3D performance](https://docs.godotengine.org/en/4.6/tutorials/performance/optimizing_3d_performance.html)
for opaque batching and distance limits. [Cornell Lab, Mallard identification](https://www.allaboutbirds.org/guide/Mallard/id/)
informed approximate body size and dabbling posture only. The two domestic
colorways and all profiles, motion and markings are original, not a claim
about a documented breed or local census. No outside art, recordings or
text have been imported.
