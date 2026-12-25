# W202 production traffic optics & driving fit

![Matched native before/after: front and lens detail](before-after.jpg)

Captured at 960×600 native render scale, same camera/light/pose, render background, real W202 civilian skin and Navruz in a Godot 4.6.3 staging scene. This is not a Panj gameplay/Android screen capture. Far texture shares the same resource and mip chain; ordinary paint/glass still follow production finishes. Headlamp glass is non-emissive. No shader/frame-time or A35 FPS claim: total submitted draws (scene including floor/driver) stayed 14 near / 9 far; triangles submitted fell in both. Shared texture adds memory and a sample in the existing trim material.

**Driver regression reproduced and fixed:** the unmodified household pose let real skinned shoes emerge below the body at road level. With the new one-time W202-specific seated fitting, the lowest skin point across 84 actual recorded adult profiles is now **0.283 m** above road instead of **-0.023 m**. The 0.218 m lower-sill check went from 84 breaches to zero. Minimum roof clearance 16.3 mm. Compared 496,859 skinned vertices upright and after a 180° chassis roll; positions in car-local space deviated by less than 0.1 mm. Far skin has no driver rig by design. This test covers the household-driver branch, not a claim about other player/guest rigs.

W202_NATIVE 2858/2858 checks, plus 101/101 shared vehicle shadow checks and twice rebuilt geometry/UV hashes. Camera/screenshot script is `capture.gd` (set `W202_OUT` to an existing folder). Actual photos, license and rebuild steps: [source provenance](../../../tools/traffic_art/W202.md). No purchase, signed package, collision change, painted shadow, resolution cut or new gameplay body.
