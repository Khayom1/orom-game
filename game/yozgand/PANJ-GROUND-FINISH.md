# Panj civic ground finish
Follow-up to the 6a2 native Panj arrival. Only game/yozgand/panj_arrival_surface.gdshader changes at runtime.

## Art decisions
- Two landscaped banks frame the inherited pedestrian promenade and sit inside the existing carriageway geometry. Distinct, drier roadside vegetation blends into the regional loam instead of painting the whole plain green.
- Leaf litter and clay at eight exact tree origins tie the reused grove to the ground. Ground detailing stays below the existing native paving, fences, and civic assets.
- The curb's stone modules use shallow chipped edges and a narrow, dusty gutter line. Both fade out on the existing zebra landings. This is authored color and microtexture and never alters the route, step height, collision, or walking clearance.
- These are game's Panj public-space finishes, not assertions about surveyed landscaping or water infrastructure. No random roadside props.

## Mobile and validation
The same 256-pixel original packed stone/soil texture is reused. The shader still uses its original three texture samples, plus small analytic masks. Runtime adds zero files except the shader byte change, textures, geometry, shadows, collision bodies, or draw surfaces. Performance on a physical handset is not tested.

Native Jolt Godot 4.6.3: 67/67 pavement/crossing ground and capsule probes, all six native civic assets, stock walks from the actual route into both bypasses, 8/8 checkpoints in 587 physics ticks with zero airborne frames and zero wall contacts. The graphics harness swaps only ShaderMaterials in the same native scene at fixed coordinates (unrelated HUD not visible).
