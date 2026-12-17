# Checkpoint visual and native review

The exterior, window, room, night and fog screenshots use the actual full Main scene in Godot 4.6.3 Mobile/Vulkan and llvmpipe. The reference is source `1cefb799` and the house update is `7277324`. The reference and candidate use the same regenerated wildlife and characters and the same camera targets. The walk movie uses ordinary W input with a scripted starting position and door request. The character went from 2.04 metres outside the frame to 0.84 metres inside. The first run ended in the doorway at 0.015 metres inside. The replay used a longer period of W input to demonstrate clearance. The stills are deliberate inspection cuts and the movie is fixed-rate capture.

The first art version had inconsistent finishes on the room partitions and exposed space above the porch timbers. The second uses the same plaster finish on the partitions and adds timber soffit coverage. Existing furniture, vegetation density, resident materials and pose quality still make the scene look simplified. This is a one-house prototype below the visual acceptance threshold.

| Frozen Main scene, 32 wall intervals | Reference / candidate median ms | Reference / candidate p95 ms | Reference / candidate p99 ms | Draw calls |
| --- | --- | --- | --- | --- |
| Street | 166.4 / 410.5 | 193.2 / 590.7 | 193.8 / 804.2 | 146 / 146 |
| Inside | 197.1 / 301.6 | 259.9 / 402.9 | 281.3 / 415.8 | 140 / 140 |
| Fog | 141.3 / 218.1 | 225.6 / 341.2 | 2128.1 / 376.8 | 115 / 115 |

The separate processes ran with changing sibling compile and QA load. The short timing samples show elapsed intervals on this shared host and are insufficient to attribute the differences. Renderer-reported video memory grew from 185,281,360 to 193,889,824 bytes. Measure actual GPU/frame-time changes with paired repeat runs on Galaxy A35 before scaling.

Four native Godot render subjects from J2 import and display at adult, elder, adolescent and child scale. Their close shots reveal floating lip geometry, protruding eyes, simplified mitten hands, visible seams, faceted hair and untextured skin and clothes. All four remain below the acceptance threshold. No new resident was mounted.

The exact sanitized J3 yard ran in Godot 4.6.3. All 24 vehicles passed the existing detached keyboard and native checks, and 2,880 wheel-clearance observations matched the published receipt. Renders expose open space under the dash to the wheels and ground, and simplified exteriors and seats. All eight visual prototypes remain below the acceptance threshold. A separate 60 Hz acceleration trace reproduced consecutive free-rev upshifts in all six manual trims. Nexia requested 2→3→4→5 over consecutive ticks while clutch engagement and torque were zero. The original green yard tests did not cover this failure.

The local Python suite ran 228 tests with one baseline-reproduced failure from the regenerated sparrow hash. Settlement passed 19, rural village world passed its existing gate, village life passed 35, village vehicles passed 20 and world save session passed 14. Native input and LAN scopes are listed in the [checkpoint](checkpoint.md).
