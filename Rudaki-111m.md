# Rudaki: 111 m Blender street slice

The independent Panj project uses the same mapped centerline and building footprints as before. Furniture, verge material, façades and roof choices are authored approximations, not a street survey. No building interiors, people or traffic are shipped in this slice.

## Build

After preparing `panj-stage.json` from the README:

```sh
blender -b --factory-startup --disable-autoexec --python-exit-code 3 \
  --python tools/build_panj_blender.py -- panj-stage.json output
blender -b output/Panj-Independent.blend --disable-autoexec --python-exit-code 3 \
  --python tools/place_civic_exteriors.py -- panj-stage.json art/civic output
blender -b output/Panj-Independent.blend --disable-autoexec --python-exit-code 3 \
  --python tools/blender_publicrealm.py -- output --stage panj-stage.json --integrate
blender -b output/Panj-Independent.blend --disable-autoexec --python-exit-code 3 \
  --python tools/verify_rudaki_road.py
PYTHONPATH=tools python3 -m unittest discover -s tests -p 'test_*.py'
python3 tools/verify_rudaki_frontage.py panj-stage.json
```

The terrain, pavement, and paint share terrain-cell planes. Original UV scale and map geometry are unchanged; the road is 55 mm off the DEM and paint is 2 mm above the road. Where a mapped source face extends past the DEM, retain its earlier extent rather than inventing more terrain. The roadway test casts mesh rays every metre at five lateral offsets across the designated slice and verifies the paint separation where present. It does not assess junctions elsewhere, certify UE collision, or measure FPS.

The added soil finish uses one 4.2 m repeat with original packed color, normal, and roughness maps. Road furniture is a separate export layer, not an expansion of the base roadway. The engine importer checksum-verifies the export layers; static layer configuration is source-only until it can run in an equipped editor.

Optional Blender eye-level quality checks (not promotional screenshots or APK evidence):

```sh
blender -b output/Panj-Independent.blend --disable-autoexec --python-exit-code 3 \
  --python tools/render_rudaki_1400.py -- panj-stage.json inspection --views both
```

Blender's camera test and stand-alone mesh verification do not count as an Android playtest. The fixed 14:00 target, single green BMW and player likeness require an Unreal 5.8 build and device validation. No FPS claim is made.

## Verified authored details

- The exact mapped slice extends from chainage 21 m to 132 m of the designated segment. It represents a design, not the verified current position of the original street furniture.
- Roadside layer adds five poles, four wire spans, two opaque branch-and-leaf canopy trees, and two dry precast runs. Geometry avoids the sampled walkway, roadway and adjacent building footprints.
- The road-facing kit adds 43 awnings, 40 downpipes, 35 access aprons and 19 partial grilles along the named Rudaki roads; its footprint checks reserve the roadway and neighboring structures. All 671 earlier door renderings and all 11,819 window assemblies remain.
- 72 eligible mapped buildings around the named corridor now have 45 gable and 27 hipped roof treatments within their individual footprint envelopes. The reference source does not verify the real profiles.
- The final Blender review condition is separate from a raw geometry pass: incomplete yard planting, diverse local façades and a higher-fidelity player likeness remain work before release; no preview image should be mistaken for Unreal gameplay.

## Delivery order

Complete the town, the single green BMW, and the playable likeness before the dedicated performance pass. The Android quality baseline remains 100% internal resolution. Any later culling, instancing, LOD, sleeping, asynchronous work or adaptive quality must be measured against that baseline and must not remove visible detail or silently downscale. Temporal antialiasing at native resolution is not a substitute for a tested upscaling mode.
