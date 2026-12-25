# Corolla S 2012: isolated Godot close-camera evidence

These are native 960×600 Godot 4.6.3 Compatibility images of the exact district car through its game loader. Review lighting/camera are fixed across each pair. These are **not** street gameplay, Android output, an FPS reading or manufacturer photographs.

- [Seat before](seat-before.png) and [with the graphite CC0 weave](seat-source.png).
- [Restored model, stock flat lamp emission](low-beam-uniform.png) and [same geometry, focused filament](low-beam-focused.png). Only the two existing light-bowl meshes are overridden when switched on. Light intensity falls away from the bulb; reflector and clear outer lens remain distinct. The rest of the shell, collision and independent beam emitters are unchanged. In the same crop x=55…553, y=278…395, pixels above 245 in all three channels drop from 4,894 to 414. This compares identical frames and is not a photometric measurement.

Godot headless `qa/yozgand_corolla_art_test.gd`: 85/85 with the focused shader (79/79 original restored geometry). The new tests add high-beam state and check that changing one car never illuminates its neighbor. `qa/corolla_source_textile.gd`: 12/12. The headless driver cannot measure Android frame time.
