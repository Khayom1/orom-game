# БЕМОРХОНА · Chashmasor rural hospital

A new fictional rural hospital built at the southern approach to Chashmasor. The existing school, public reception, residences and roads remain in place. A compact south-facing pedestrian forecourt with separate paved waiting wings, benches and wayfinding extends the built-up village frontage without editing terrain or cutting into stock road surfaces. The route from the valley road runs west to a turn before the access ramp.

| Anchor | World (X, Y, Z) |
| --- | --- |
| Hospital and phone marker | (255, 92, 1491.5) |
| Ramp toe / walking destination | (255, 92, 1483.70) |
| Clear turning area | (255, 92, 1483.00) |
| Main valley road connection | (280, 92, 1483.00) |

The LOD pair uses original overtly fictional artwork, Tajik signs and a non-protected heart/pulse motif. The close model includes an entrance and waiting reception, an open examination room and a short-stay ward with three beds. The distant visual is render-only. A separate static body with native primitive collisions supports walking up the ramp, through the doors and into the public rooms regardless of visual LOD. The phone displays a hospital pin and directs walking to the foot of the ramp. The facility loads and unloads with Chashmasor.

This contribution adds a building and visitable public spaces, not treatment, diagnosis, staff or NPC scheduling, payment, LAN authority or a save schema. No claim of code-compliant accessibility or actual medical use. Moving or relabeling real institutions, insignia and protected emblems is out of scope.

Run with the project's standard licensed assets and Godot 4.6.3. Proof uses software Vulkan Forward Mobile for images, not a phone performance or APK release test.

## Validation and sizes

Independent native appearance review of the exact close GLB: exterior **79/100**, lobby/reception **74/100**, three-bed ward **75/100**, exam room **72/100**. These are editorial checks against a high-quality game art target, not device measurements or certification.

- Near: 2,654,900 bytes, SHA-256 a7c13542185e517d4a48b0f7148d804667c29ea04833e22353ab88b04967e937.
- Far: 169,520 bytes, SHA-256 1fe8cfe896612e19431c76b87d85f915b455329e694c41c611428d680f7104a5. The distant visual has 1,064 triangles and one draw surface.

After importing the project, focused checks are available in the QA directory:

    godot --headless --path . --fixed-fps 60 --script res://qa/hospital_mount_test.gd
    godot --headless --path . --fixed-fps 60 --script res://qa/hospital_surface_test.gd
    godot --headless --path . --script res://qa/hospital_approach_test.gd
    godot --headless --path . --script res://qa/hospital_map_test.gd

The full camera/player replay needs a native graphical Mobile renderer and an existing writable output directory:

    godot --path . --fixed-fps 60 --script res://qa/hospital_game_proof.gd -- /path/to/output

The dedicated mounting and surface tests use stock Player inputs and the actual imported models. The approach test measures the built walk/forecourt strips against the world terrain and checks clearance to the furniture. The proof runner records actual OROM frames, not generated illustration.
