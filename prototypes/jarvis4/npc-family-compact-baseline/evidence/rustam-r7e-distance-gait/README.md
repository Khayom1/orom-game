# M5 / R7e distance-driven gait replay

Detached test only. No game settings, production controller or assets modified. Requires a separately supplied GLB matching the SHA256 in the receipt. Use official Godot 4.6.3 in a dedicated scratch project folder:

    godot --headless --path . --fixed-fps 60 --script res://variable.gd -- /absolute/rustam_r7e_near_webp.glb /absolute/gait.json 1.4 correct 60
    godot --headless --path . --fixed-fps 60 --script res://variable.gd -- /absolute/rustam_r7e_near_webp.glb /absolute/bad.json 1.4 raw 60

The second command is expected to fail with 'stationary sole error' and exit code 4. The first numeric argument and the final 60 are positional compatibility arguments inherited from the constant-speed test. This replay fixes its own 60 Hz step and speed schedule. The raw case advances the gait at fixed cadence but keeps the same supporting plane compensation, speed commands, collision shape and engine settings as the distance-based version.

A 1.70 m high, 0.30 m radius capsule walks straight into a box wall on flat ground. The sampler binds an imported walk + idle AnimationPlayer and reads horizontal displacement after move_and_slide. It uses no extra animation assets. A ray estimates the local floor plane; the body is never moved by visual compensation. Rigid-sole vertices are reconstructed from 508 imported samples per foot via actual skin bind xforms. The maximum error compares points to the first pose in each normalized flat stance window, not every frame of heel roll or the idle crossfade. The 102 normal and 105 control samples correspond to slightly different stance windows because the two methods deliberately advance clip phase differently. The wall trace SHA256 uses 225 little-endian float32 Z positions. Both normal GLBs had identical measurements other than source hash; both and the bad control had identical body Z trace. No claims about turning, reverse, arbitrary slopes, pauses beyond this test, garment quality, GPU skinning, device performance, full game or integration.

## Independent replay, 2026-12-17

The checked version of the engine was official Godot 4.6.3 (7d41c59c4). Both JSON files independently reproduced byte-for-byte against the first execution; the intended-negative command exited 4, with the single expected failed stance assertion. The distance version passed 465 assertions, 0.136 mm worst planted-sample drift versus 163.33 mm for the intentionally wrong fixed-clock control. The complete body displacement traces had identical SHA-256. This is one synthetic staged straight-walk scenario with an exact review-model asset, not a field measurement or a production integration.

The scripts in this directory are stored as inert text and the directory is explicitly hidden from the stock Godot filesystem scan. To replay, copy the four .txt files to a separate scratch directory and remove their .txt suffixes before opening it as its own project. Do not run with the game's project root or change its export preset. The review model is intentionally not included. R7E remains held for close-up realism and does not certify a whole household.
