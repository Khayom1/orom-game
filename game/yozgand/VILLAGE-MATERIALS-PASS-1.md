# Ёзғанд: roofs and cultivated ground, pass 1

- Roof finish (existing corrugated sheet-metal and cement tags only): metric
  surface gradient drives the lighting normal, with distance filtering for
  fine ribs. A filtered sample of the existing relief tile replaces two
  procedural noise evaluations; there is no added texture resource or emission.
- Field finish (existing cultivated-ground tag only): parcel tints and the
  existing filtered tile replace hard synthetic strips. Subtle parallel crop
  rows fade as the pixel footprint grows. Field boundaries and parcels are
  unchanged, not feathered. Existing roads, drainage and play geometry are
  untouched. No new material pass, mesh or collision.

## Evidence

Exact baseline: `820dc198dc464573cc0593e029a541c32ee0e9c8`.
Godot 4.6.3, Linux software OpenGL Compatibility, llvmpipe, 960×540.
Four matched daylight views were captured in the existing
`qa/yozgand_joint_capture.gd` authored district harness; not a live Android
session. Draws and primitives in each view were identical before and after:

| View | Draws | Primitives |
| --- | ---: | ---: |
| Village overview | 874 | 142050 |
| North road | 296 | 162129 |
| Mosque road | 166 | 117475 |
| Orchard lanes | 247 | 146468 |

The exact-shell collision hash matched at 127 chunks
(`36cc9e1bced8f068b4dce575d1ad145f83124a11843da571098a89f579c958db`).
The roof shader also rendered in an independent Godot 4.6.3 Mobile Vulkan
software fixture with 19 source shells and the same submission counts in four
matched views. This was not a full Mobile district benchmark. Night lighting,
temporal shimmer, physical Galaxy A35 FPS/thermal behavior and a whole-village
80+ art rating are not established by these tests.
