# Shared alpine horizon · OROM 0.5

The previous panorama used a luminance/color key to separate photographic hills
from sky. Foreground tree silhouettes survived the mask, creating conspicuous
ghost shapes across the horizon and its lake reflection. The new horizon uses
an original layered alpine atlas with explicit alpha coverage.

`tools/build_distant_ridges.py` deterministically authors three fictional ridge
layers, relief, snow and atmospheric separation in a 4096 × 512 RGBA atlas.
`assets/surfaces/distant_ridges.json` records its source, size, SHA-256, seed and
CC0-1.0 provenance. It is original generated artwork, not a claim of photographed
Tajik geography or traversable mountain geometry. The committed generator uses
Python, NumPy, SciPy and Pillow; no paid service, remote generation or proprietary
asset is involved.

`shaders/lake_sky.gdshaderinc` samples that same angular coverage for both sky and
water. Explicit alpha replaces the brightness key. The water no longer fades
back to the old photograph offshore, which had reintroduced the tree silhouettes.
Reflection atlas sampling includes a derivative-based mip footprint. Original
clouds, gradual weather, sun/moon, night, mist and horizon lighting continue to
operate. The existing broad photograph remains a sky lighting probe where used;
it is no longer the visible terrain silhouette.

The first procedural relief pass had obvious column streaks. Actual full-scene
review exposed the problem; the generator was revised to smooth the ridge
lighting gradient and warp drainage detail by altitude. The final atlas removes
those vertical bands. The hash/provenance/coverage test passes. Eight actual
weather captures (`qa/weather_capture.gd`) were rendered and inspected, including
sunny, dawn and night. The native scene screenshots show the new silhouette and
reflection; they are Linux software-rendered evidence, not Android FPS proof.

The result is still stylized baked terrain, not photogrammetry or physically
modeled distant mountains. Existing fine water reflection/vegetation shading and
the traversable upland shapes need further art refinement for the requested
cinematic target. The horizon fix removes a visible compositing defect without
claiming the overall graphics target is finished.
