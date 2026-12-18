# Yozgand — controlled lane-material pass

Scope: existing south residential approach around local x/z (-16, 211), not a new district. Seven eligible sealed envelopes received three distinct families of weathered limewash, keyed to existing map-derived gameplay shell IDs; these are artistic choices, not a record of what any real dwelling or owner uses. Existing masonry is cooler and gives a stone foundation contrast. Wear is anchored to plinth height and eave shadows rather than drawn as periodic dot splats; substrate variation reuses the current shared tile. An attempted normal perturbation was removed after it produced visually harsh speckles in the grazing sun; final colour and roughness are calibrated without it.

The visual ground-repair field is zero outside local x=[-66,16], z=[173,253], feathered toward all edges within that box. The gross tile area is 6,560 m² (0.00656 km²) of a selected 0.5476 km² Yozgand area; footprint of nonzero tones is smaller. It tracks seven game shells, their selected boundary walls and five approved gate apron entrances, with no new roads or building area. No terrain geometry, floor grade, collider, lamp, family home interior or civic destination was modified. The procedurally baked 144×144 RGB source PNG is 11,523 bytes; source import with mipmaps 15,478 bytes. No changes to geometry, number of materials on individual batches, or collision. One mask sample and two additional samples from the preexisting grain texture are used only in the small inside-tile ground shader branch; an Android performance measurement is not implied.

Verified in Godot 4.6.3 against branch snapshot 6a2cfdaf547702d1326ca84e9d5bbdb3a91e43fd.
- Import plus all 145 frontage contacts and 40 entrance/approach support probes pass.
- All 127 shell collision batches retain the exact native face hash `a3c7fd66e0921be260f0816f6cdf3fab339027c0a16a289aec156185eb447a42`.
- 7/279 closed game envelopes receive the new variation. None of the 20 enterable home interiors or existing civic facilities are included. No district-level score is inferred from this selected lane.

## Reproduce
Run `python3 tools/bake_yozgand_lane_contact.py` at repo root. This authoring tool reads committed game geometry and makes procedural material masks; it requests no imagery or external APIs. Import the PNG with its .import settings then run `qa/yozgand_all_sides_frontage_test.gd` and `qa/yozgand_shell_collision_hash.gd`.

## Next look-development scope
The first playable western arrival around local (-150, -18) has seven additional eligible game shells (five dwelling candidates and two service shells) and one already-planned apron in candidate x=[-179,-120], z=[-41,1]. Reuse the mode profile and ground-mask workflow separately there. A transparent housing/interiors workstream should start with a real game walkthrough of H01/address 121 (gate local x/z approximately -66.756,-172.708): capture the step across the sill, turning in the passage, daylight/dusk into the living room, and justify any furniture/lighting retouches without changing room logic. Never roll exterior material treatment into an interior automatically.
