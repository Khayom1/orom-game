# Code38 stable driving reflections

A reproducible Ultra-only source bug: the local probe's circular 71 m release boundary could cut a fully weighted road cube, even though the camera remained about 21 m inside its native box. Moving diagonally from (50, 50) to (50.3, 50.3) removed the cube in one frame. The local cube also contributed ambient illumination, changing the apparent grade.

The probe now contributes **specular reflections only**, retains the fixed global sky/sun/exposure, fades smoothly across 42–67 m and reaches zero before retirement. Capture is inhibited above 3 m/s and held for 1.25 s after movement. It starts at zero intensity, waits at least ten process frames, then eases over 0.85 s. Original local capture resolution, shading, native framebuffer and shadow ranges remain unchanged. The existing regional sky radiance remains at all speeds. Wet/period changes retire the old cube gradually. A genuine far teleport may clear an off-range probe immediately.

Native Godot 4.8 headless results:
- code38_reflection_stability: 10/10, 90 km/h diagonal, 0→0 across the old cutoff, stationary capture and wet replacement.
- panj_ultra_mobile_render_policy: 22/22.
- yozgand_reflected_district_sections: 38/38, actual village/corridor/Dehbaland geometry and native reflection probes.
- fixed_afternoon_display_transfer: 12/12, scene grade and scale unchanged.
- visit.gd parser check passes.

This verifies the software lifecycle and state contracts, not physical Galaxy A35 GPU output. Below Ultra the local probe bank is absent; other sources of a similar report on the phone are not established. No APK was built or published.
