# Code38 overnight source review — 27 December 2026

Source review only; not an APK or a certified release. No Code36 or main change. Exact production source is `2a16f06ab2bf9a08b03a4c9f578c8f195dd248d8`; room-code QA comes from `d559560279511d2fa9f2953bcd08118c8938b958`. Both diverge from fb3fe1b05feba4f75a117e5fefbf0167f50856b3 only in tests, CI and runner tooling.

## Prior exact CI evidence
- [Godot 4.6.3 native run](https://github.com/Khayom1/orom-game/actions/runs/52009213538): Continue recovery and preservation 61/61 including healthy save, unsafe position and actual occupied BMW; BMW docked phone, D/R and valid recovery 28/28; Porsche cockpit 10/10, driving 66/66; LAN two/three-peer 72/72 with visible lamps, phone poses, flashlight, and brake state; CPU exact parity 25,417/25,417; imported authorized menu music lifetime 37/37.
- [Room-code loopback TLS WSS run](https://github.com/Khayom1/orom-game/actions/runs/52009257318): host/guest 75/75, actual menu and protocol; no private screen/image sharing. This is not an external Internet or two-Android-device certification.

## Physical device target
Owner reports SM-A356E Mali-G68, native 2340×1080 at 100%, actual 15–23 FPS; GPU 62.14 ms, process 44.27 ms, physics 41.61 ms (different measures, not additive). 60 FPS requires 16.67 ms per frame. True UHD 3840×2160 has 3.28× native pixels, not the physical display resolution. [Panj software Vulkan baseline](https://github.com/Khayom1/orom-game/actions/runs/52006918081) and [real Yozgand render](https://github.com/Khayom1/orom-game/actions/runs/52007507195) contain actual 30-frame native/UHD captures on llvmpipe, not Mali. Native AA4×, UHD static SMAA in those tests. Separate hosts are not comparable A/B runs.

[Terrain isolated A/B](https://github.com/Khayom1/orom-game/actions/runs/52013830648): exact pixels 7+3 views, all twelve paired measurements favored candidate but median gains 0.87%, 0.18%, 0.021%, native no AA, software only. Not integrated. [Reflection baseline](https://github.com/Khayom1/orom-game/actions/runs/52013923761): first and recreated active capture differ, count1 never reached; production count4 retained.

No physical Galaxy A35 attached; not certified 4K/60. No final APK published. Device measurement needs actual render extent, frametimes, P95/P99, thermals and sustained play.

Primary references: [Godot optimizing 3D](https://docs.godotengine.org/en/4.6/tutorials/performance/optimizing_3d_performance.html), [Arm/W4 Games Godot on Arm](https://developer.arm.com/community/arm-community-blogs/b/mobile-graphics-and-gaming-blog/posts/optimizing-3d-scenes-in-godot-on-arm-gpus), [part 2](https://developer.arm.com/community/arm-community-blogs/b/mobile-graphics-and-gaming-blog/posts/optimizing-3d-scenes-in-godot-on-arm-gpus-part-2).

## 04:30 update
- [Consolidated strict native CI](https://github.com/Khayom1/orom-game/actions/runs/52020828492) and [WSS](https://github.com/Khayom1/orom-game/actions/runs/52020828520) both passed after explicitly releasing the save-test scene and checking checkpoint bytes still exact. Earlier teardown error remains in the previous run log.
- [Avatar candidate full strict Godot 4.6.3 CI](https://github.com/Khayom1/orom-game/actions/runs/52023194016): actual verified 1,456/1,456 exact bone transforms/animation clocks across four real calibrated vehicles and two rigs, including phone/steering/strength invalidation. All nine paired 1,200-update host CPU measurements improved; 232,660→218,514 µs median (6.08% isolated pose update, about 0.0118 ms/update), not full game FPS. This candidate is carried into the source review, whose exact tree will rerun the strict native and WSS gates.
- [Settlement guard fixture](https://github.com/Khayom1/orom-game/actions/runs/52018571272): 7/7 existing views and six actual 2340×1080 4× MSAA / UHD 3840×2160 SMAA views pixel identical (peak 0 LSB in timing images); native 0.31–1.93% median software rendering gain; UHD mixed (-0.059% to +0.94%). Not integrated; insufficient benefit and route shader not independently tested. Production visuals untouched.
