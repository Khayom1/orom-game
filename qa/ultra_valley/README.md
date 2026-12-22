# Ultra: depth beyond the gate, ground inside the plot
Only on Ultra, Yozgand's existing daytime angular horizon is shaded from a compact 30km DEM raycast. A single filtered texture fetch runs only on pixels that already had measured mountain silhouette, never in the cubemap, sky above the silhouettes, or at dusk/night. Original sky limits are unchanged. More distant ridges lose contrast; near-facing folds respond to the authored Ultra afternoon light. The angular reference remains the mosque origin, not a parallax-correct mountain mesh. Source accuracy, acquisition dates, credit and original band definitions: [existing terrain sources](../../assets/panj_yozgand_real/terrain/SOURCES.md). This is historical terrain interpretation, not surveyed contemporary mountain detail.

On village native soil, the existing rear-garden layout now has paired furrows, broken crop color, open turning lanes and soft ends following each plot's original axis. Only existing rear-crop masks participate, not orchard floors, roads, source footprints, household or civic pads. Crop choices/rows/aisles are original game art, not measured agriculture. At distance, individual lines blend into larger strips to limit shimmer. No other graphics modes load either asset; original terrain heights, shapes, colliders, roads, streamed chunk logic, HUD, reflection cameras and draw surfaces are unchanged.

## Rebuilding the study
Use the two original N37 E068/E069 Copernicus GLO-30 files in the terrain credits. No elevation tile or external picture is packaged. At the project's original centre in EPSG:32642:
```sh
gdalbuildvrt mosaic.vrt e068.tif e069.tif
gdalwarp -t_srs EPSG:32642 -te 474840.4274923 4096571.09812067 536280.4274923 4158011.09812067 -ts 1024 1024 -r average -ot Float32 mosaic.vrt study.tif
gdal_translate -of ENVI -ot Float32 study.tif height.raw
python qa/ultra_valley/bake.py height.raw /absolute/output-directory
# Build the tile separately: python qa/ultra_valley/crop_tile.py /output/crop.png
# For ridge, beds, and crop (absolute paths; outside game source):
godot --headless --path /blank-test-project --script /repo/qa/ultra_valley/pack.gd -- /output/ridge.png /repo/assets/panj_yozgand_real/terrain/ultra_ridge.res
```
Float32 little-endian input; NumPy, SciPy and Pillow for the offline build. Capture `garden-field` and/or `valley` using the fixed [stock Solo harness](../ultra_reference/README.md). These resources add 100,316 bytes in three portable textures combined, not an Android payload or FPS measurement.
