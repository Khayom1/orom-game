# Corolla S 2012: district display packs

> Historical R3 baseline. For the current refinements, pack checks and limits, see [the Corolla realism follow-up](OROM_COROLLA_REALISM_TJ.md).

The district uses the existing original Corolla S R3 exterior, manual cabin and wheels, not substitute Astra geometry or a new authoring model. The [review source and editable scripts](https://github.com/Khayom1/orom-game/tree/e61744632bf5d0dd26de117558e20a6767993b92/prototypes/jarvis4/corolla-s-factory) stay outside the game download. The self-contained source GLB is 6,748,620 bytes, SHA-256 `ace2c4fc65266c9ef17ed3aefe35b50682f21a1b65510a6d4665c078f1c5a5da`. It is an original interpretation, not manufacturer CAD.

| Role | Packed bytes | Decoded GLB bytes | Scene triangles | Mesh surfaces |
| --- | ---: | ---: | ---: | ---: |
| Driving / nearby | 1,245,108 | 2,535,808 | 80,766 | 89 |
| Parked at distance | 248,716 | 436,596 | 16,141 | 52 |

One near/far pair (1,493,824 bytes) serves both instances. Not an APK-size or FPS measurement. Near keeps the authored magnetic-gray body, wheel assemblies, front calipers, transparent glass, three embedded art textures, driver/passenger seats and dashboard. Far uses simpler bodywork, opaque glass and no cabin. Wheel centers are at X ±0.75819 (front) or ±0.76073 m (rear), Y 0.31595 m, Z ∓1.3005 m; negative Z is forward. Calipers do not rotate with the tire. The index seat datum samples the top center of the actual driver cushion.

Rebuild with Blender 4.3.2, the glTF add-on and zstd CLI, starting from a checkout containing the linked revision:

```sh
git show e61744632bf5d0dd26de117558e20a6767993b92:prototypes/jarvis4/corolla-s-factory/Toyota_Corolla_S_2012.glb > /tmp/OROM-Corolla-R3.glb
blender -b -t 2 --python-exit-code 1 -P tools/build_corolla_district_lods.py -- /tmp/OROM-Corolla-R3.glb /tmp/orom-corolla-lods
python3 tools/materialize_district_fleet_art.py --corolla-packs /tmp/orom-corolla-lods
godot --headless --path . -s qa/yozgand_corolla_art_test.gd
```

The builder refuses a mismatched review model; the materializer validates the decoded buffers against both known LOD hashes. The importer test loads the shipped .orom files through the same loader as the district, checks dimensions, wheel and mesh centers, cabin tier and finite bounds. It is not a physical Android test or a claim of a visual score. The close-view mirrors retain their original housings and glass: simplifying those paired surfaces produced artifacts during the same-camera comparison. The two raw GLBs, master review project, renders and build-time artifacts do not belong in the export. The archive/old fleet remains separate from the active selection.
