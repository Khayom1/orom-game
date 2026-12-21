# Rural traffic fleet: seven moving vehicle designs

The existing civilian schedules now choose seven distinct vehicle models by trip identity (not random paint). This does not change the four playable vehicles or sell new seats. The new models are traffic art. The Sprinter serves the wide РБ08; the village and Panj narrow networks choose from the other six. The photo-fork's original commuter keeps its known body.

All authored road traffic retains occupancy and brake/yield guards. Increased variety does not increase simultaneous bodies. Solo street and corridor traffic share one detailed driver/model, promoted within 18 metres and retained to 24 metres. Other visible cars use their own distance shells. The same trip ID and direction deterministically reconstruct the same model on Friends clients.

The van is 5.91m long and 2.43m over its mirrors. Its trips never enter the narrow village/Town terminal turns. It eases onto the existing gravel shoulder in the last 38m of its signed trunk service and waits if followed. Front/rear axle contacts, clearance hull, lamps, wheel spin and driver seat are vehicle-specific.

## Native desktop Godot 4.6.3, Android-safe profile
Production code/assets overlaid on the code31 exported game; opened the real title and pressed Solo using touch input. Not a test on a physical phone.

| Scheduled model | Observed travel (m) | Wheel pivots rotating/steering | Contact overlaps |
|---|---:|---:|---:|
| daewoo_nexia | 66.1 | 4 | 0 |
| lada_niva | 68.4 | 4 | 0 |
| mercedes_c_class_w202 | 66.4 | 4 | 0 |
| mercedes_sprinter | 68.8 | 4 | 0 |
| opel_astra_g | 75.4 | 4 | 0 |
| toyota_corolla_s_2012 | 73.0 | 4 | 0 |
| vaz_2107 | 70.7 | 4 | 0 |

* Natural departures, actual near/far scene paths, seated driver's head inside each new cabin, zero identity replacements: 42/42. Peak 2 corridor bodies, 1 detailed rig.
* Both minibus directions: 9/9 each. Scanned 3,733 native poses total at 3m intervals across both directions; no sampled body edge exceeded the authorized carriageway or its terminal verge. Both real arrivals braked with all four tires supported, ending 2.27m to the right of the through lane.
* Same preexisting West taxi pull-aside: normal 07:53 and 19:22 departures 9/9 each; photograph fork and its fully obstructed shoulder 6/6 each. Clear shoulder: two original bodies pass and resume. Physically blocked shoulder: no teleport or forced move.
* Native host/guest traffic controller integration 17/17; this is not a three-phone network, microphone, or physical LTE measurement.
* No new phone UI, traffic seats, game quality or rendering-resolution settings. A Galaxy A35 FPS/thermal result is not claimed.

## New shipping scene data

Sizes are the binary PackedScenes, not the APK delta. Texture estimate is for resident base images at four bytes/texel per texture; driver and GPU/runtime overhead are not included. Standalone audit loaded all ten scenes with no external dependencies or scripted or physical nodes.

| Scene | Bytes | Triangles | Draw surfaces | Largest texture | Base texture bytes | SHA-256 |
|---|---:|---:|---:|---:|---:|---|
| daewoo_nexia_far.scn | 540972 | 6150 | 2 | 512 | 1048576 | 99948dc56daa9eda9c089d19b0d49b5dcea48263b8b7fce5cb2a8109ad155da3 |
| daewoo_nexia_near.scn | 2039534 | 23580 | 6 | 1024 | 4194304 | 633c7aa07ed3a724574e98065ec2883c0798471aceeb1bb5e85950facd100895 |
| lada_niva_far.scn | 96311 | 6387 | 2 | 76 | 2432 | 773b73356398db7c73394f7cdf3ca63539ba1ef65d021bd16aebf0444bd6abff |
| lada_niva_near.scn | 189178 | 13785 | 6 | 80 | 2560 | 691b258ea336d2639a13177b205954a835a498899600e167d4305d51e6661eda |
| mercedes_c_class_w202_far.scn | 52094 | 3198 | 7 | 0 | 0 | 79c117354302e6d3613141dee7de9899d571a6b7e25d3fbc30483918176a5fb8 |
| mercedes_c_class_w202_near.scn | 170760 | 13650 | 7 | 0 | 0 | a27b116e0e3897f16c3c91258643ccf677ba1408c5ec661fdd1e11b5b928e969 |
| mercedes_sprinter_far.scn | 272116 | 6483 | 3 | 512 | 1048576 | fe01f1117a649199f3cb4a9c66c4604510674a2e04307f5682adcbca5c8fd2ba |
| mercedes_sprinter_near.scn | 911345 | 14310 | 7 | 1024 | 4194304 | 394cfad75ed7280a426e7be642b149c850ac33d215d7e9df63b11ebed27e3bd9 |
| vaz_2107_far.scn | 189933 | 4422 | 10 | 256 | 1572864 | 9d5a1250d3499e83de0c91b57d01cdb7b189220a0b5ac56cb70dc31926bda74d |
| vaz_2107_near.scn | 615744 | 19905 | 10 | 768 | 5472256 | dab95109efc1583b754cd6865b0524b20dcbed7a454444ac1ef62eb3a9cfa15f |

Total new scene bytes: 5,077,987 (4.84 MiB). Creators and adaptations: [packaged attribution](../../assets/traffic_fleet/ATTRIBUTION.txt).
