# Acceptance standard for every OROM asset

Default for the Panj/Unreal 5.8 branch: don't treat a primitive, rough blockout,
flat proxy, or placeholder texture as finished work. The user need not repeat this.
Validate visually at a plausible street-level/close distance as well as in context.

- Start from verified shape and placement where available; where missing, design
  plausible original detail and mark the provenance. Don't guess a location and
  present it as confirmed.
- Floors/road edges, windows, doors and façade joins need real depth, believable
  scale, material boundaries and no visible holes, overlaps or texture stretch.
- Use separately tuned physically based material colour, surface roughness,
  normal detail, reflection and glazing, rather than a single flat grey material
  or global gloss. Visible details must not depend on a hidden interior.
- Keep the exterior-only building scope until changed. Save production source in
  Blender and stage it for Unreal 5.8; don't change the old Godot game.
- Test asset structure and shaders on export; share real Blender proofs as such.
  Unreal runtime, Android/FPS and native-resolution claims require separate evidence.
- Optimize UV reuse, batching, spatial culling and offscreen work. Do not reduce
  native resolution or remove visible features in the name of optimization.
