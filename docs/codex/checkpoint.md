# Code16 continuation

## Rollback and source

The signed reference is OROM 0.5.0 version code 16, ARM64, package `com.orom.stillwaters`, source `1cefb799ad4b6519b02ead0aded31d546c5cdf31`. [Original artifact 16883639785](https://github.com/Khayom1/orom-game/actions/runs/49544759209/artifacts/16883639785). Its downloaded ZIP matched the archived SHA-256. The 169,936,436-byte APK matched the delivery hash, and the local pinned apksig 8.6.1 verified v2/v3 with zero warnings and errors. [Verification receipt](code16-apk-verification.json).

The desktop runs use Godot 4.6.3 build `7d41c59c4`, executable SHA-256 `f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3`. The original raw prepared-assets artifact was no longer listed by GitHub. The code16 worktree and candidate both used rebuilt copies of licensed assets. The upstream model and animation input hashes were checked. Re-exported objects including the sparrow, rock and character GLBs differ in bytes from the December 15 delivery. One Python wildlife check fails on both local worktrees because the rebuilt sparrow does not match the original manifest. The manifest pin stays intact. This makes the reference screenshots a matched local code16 rebuild. Use the signed artifact for rollback.

## Implemented

- The exact v0.1.3 Rocketbox animation archive supplies inputs after drift of the two Pages animation GLBs. The build checks archive length and SHA-256, then checks the original pinned length and SHA-256 of each selected GLB. The cold rebuild matched the manually restored reference outputs byte for byte.
- Application pause, application focus and window focus jointly gate control. Loss of control empties held input. A host drops control packets while blocked and resumes on a fresh packet with the same valid driver/seat. The new native focus regression reproduced ten failures before the fix and cleared all 23 checks after it. Control context passed 26 and integrated product passed 45. Two actual ENet peers passed the readiness-corrected previous fixture with 55 host and 22 client checks. The earlier peer fixture sent W before the client owned input and failed that stage.
- Home `home_01` uses photographic plaster, roof and foundation material maps, above-head timber and a woven textile. The prototype is limited to one existing dwelling. Stable IDs, dimensions, opening collisions, interaction positions, schedules and home assignments use existing code paths. The three Poly Haven material sources are listed by author, download URL, hash and license in `assets/surfaces/sources.json`. The original rug is reproducible with `tools/build_iyvon_rug.py`. Only original geometry or appropriately licensed assets are used. Locally plausible visual references include [rural hill dwellings](https://commons.wikimedia.org/wiki/File:._-_panoramio_(119).jpg) and [a traditional Tajik porch with suzani](https://commons.wikimedia.org/wiki/File:A_corner_of_a_traditional_Tajik_house_decorated_with_Suzani.jpg). No pixels from the reference photographs ship in the game.

## Reproduction

From a clean checkout, use the project workflow's licensed asset preparation commands and configure compression before baking. The bake should produce 48 meshes. Render evidence uses arranged inspection cameras and Mobile/Vulkan on llvmpipe. Use a fresh user-data directory and keep the same generated assets for paired comparisons.

```sh
godot --headless --path . --editor --import
python tools/configure_imports.py
godot --headless --path . --editor --import
godot --headless --path . --script res://tools/bake_settlements.gd
godot --path . --rendering-method mobile --rendering-driver vulkan --audio-driver Dummy --disable-vsync --script res://qa/iyvon_capture.gd
godot --path . --rendering-method mobile --rendering-driver vulkan --audio-driver Dummy --write-movie build/iyvon-walk.avi --fixed-fps 20 --script res://qa/iyvon_walk_capture.gd
godot --headless --path . --script res://qa/settlement_test.gd
godot --headless --path . --script res://qa/product_focus_test.gd
python -m unittest discover -s tests
```

The capture harness expects a `build/` output directory. The video uses fixed 20-FPS encoding. Timing measurements use separate wall-clock intervals from the full scene with gameplay frozen and should be interpreted with the recorded host/driver.

## Pending integration

The owner confirmed J2 stopped and did not save a final handoff. Continue from published immutable J2 checkpoints. The inbox records J3's STOP and exact final handoff. See the [requirements matrix](requirements.md). For the next pass, compare the household fixture against the full game using real identifiers and migration tests. For the fleet, close the visual cabin gaps, validate recognizability against lawfully viewed reference imagery and version the fleet-length/save assumptions before mounting it. Home furniture, lighting, ground transitions and overall silhouettes still need a realism pass. Galaxy A35, combined production regressions and signed ARM64 acceptance are open. The Android workflow runs on pull requests including drafts, so this source-only branch is the current review checkpoint.

## LR-126 service attendance

Published J2 references `59dd2db4`, `1f0dec9e` and `ebcdbde8` distinguish staff role, assigned post and observed presence. The live rural simulation now uses the same assigned-post check for opening and production. In Main, the old code produced stock with the baker three metres away or claiming the assistant's post. The replay confirms both cases are blocked. The baker makes four stock units at the assigned post during open hours and none after closing. The change uses the existing hour, job, goal and position. It adds no save fields or personnel. The existing rural-life suite passed all 41 checks, including household return, bedding and persistence.
