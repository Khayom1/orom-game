# Corolla S 2012: restored authored model and source textile

The playable car is the US 2012 Corolla **S**, graphite, owner-reference cabin with a manual gear lever. Keep the original wheel centres, rest transforms, seat sockets and window/door layout. The earlier release used the old R3 render packs although its review/build tooling already referenced the later pair.

## What ships in the review source

- Both self-contained compressed Godot loader inputs are restored byte-for-byte from [the original project revision](https://github.com/Khayom1/orom-game/commit/f146cc96e4e77be7b62c6108490fad212c8d858a). Their decoded pins match `tools/materialize_district_fleet_art.py`. The existing partial view-independent shader batch remains enabled and tested. This is recovery of the project's *own* matched geometry, not a third-party replacement vehicle.
- The close asset now has distinct outer clear covers and separately addressable low-beam optics, trimmed door cards, visible shaped deflectors, and separate side/rear glazing. Both tiers retain their four wheel pivots, dimensions and seat datum. Near: 84,998 triangles; far: 16,904. The shared pair grew by 71,612 compressed bytes vs the earlier two packs. No physical vehicle parameters were adjusted.
- The former small generated weave of the near car is replaced on the existing textured seating insert, not the whole interior: Lennart Demes / ambientCG, [Fabric 012](https://ambientcg.com/view?id=Fabric012), [CC0](https://docs.ambientcg.com/license/). Source archive SHA-256 `86811a1e4eb18def5ce8e1ed5b894407958f40b3d68966edf735efc43f7a0896`. See `tools/corolla_textile/prepare.py` to derive the charcoal 256×256 image from that archive. It is an authored procedural material, not a scan or Toyota upholstery CAD. Original charcoal colour, UVs, material roughness and mesh indices remain. One existing textured draw, shared by the two nearby cars; no added shader pass or texture sample, and no far-cabin texture. The shipped source includes only the derived albedo and mipmapped mobile import configuration.

## Why no substitute shell

- [Toyota's 2012 release](https://pressroom.toyota.com/2012-toyota-corolla-adds-new-audio-amenities/) identifies the 2011–2012 styling. [Toyota's model change](https://pressroom.toyota.com/toyota-2014-corolla-sedan-design-reliability/) describes a longer wheelbase (+100 mm) and changed body. [Armored Wave's E180](https://www.artstation.com/artwork/Dvo1Oo) is not the existing car's generation or owner-specified trim.
- [AlexsLaizberg's free E140](https://3dexport.com/3d-model-toyota-corolla-e140-sedan-112909) is tagged EU, not the US S, and the listing's licence forbids redistribution as retrievable art. Free price is not permission to put this file in a public source repository.
- [Car3D's US S listing](https://car3d.net/3d-models/toyota/toyota-corolla-s-us-2013/) advertises 620,000 polygons; the inspected listing did not establish a free licence for redistribution of editable model assets. None of these models were placed in the project. This is a qualified search result, not a claim that no fitting asset exists.

## Validation

Native Godot 4.6.3, restored packs + source textile:
1. `godot --headless --path . -s qa/yozgand_corolla_art_test.gd`: earlier R3 baseline 65/75; restored geometry 79/79. Additional fitted nodes account for the four extra counted checks. Both cars can toggle their surfaces independently in both LOD banks.
2. `godot --headless --path . -s qa/code36_rigid_finish_batches.gd`: zero failures; 125,502 close and 22,110 far triangle-corner indices checked for the restored Corolla; no positional change. Only batch-eligible draw surfaces condensed.
3. `godot --headless --path . -s qa/corolla_source_textile.gd`: 12/12; one textured insert still uses the original 888 indices. One texture shared by both close render instances; far mesh omits the cabin. No APK or physical phone test in this change. No A35 FPS or vehicle likeness percentage is claimed.

Fresh stock project start also depends on the separately pinned player/NPC source assets, noted in JARVIS_HANDOFF.md. An isolated model test or rendered car does not establish complete stock multiplayer/gameplay or phone performance.
