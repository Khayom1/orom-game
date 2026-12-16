# LR-060 · Bogiston household shelter pilot

**Empty native fixture only.** Pilot associates the stable identifiers `bogiston`, `bog_home_03`, `bog_family_03` (Азиз and Мадина) from exact [#30 `e9421b6`](https://github.com/Khayom1/orom-game/pull/30). [#28](https://github.com/Khayom1/orom-game/pull/28) and [#40](https://github.com/Khayom1/orom-game/pull/40) retain this existing-home binding. No production placement, resident assignment, claim of animal ownership, number of livestock, movement of current hens/goats, global save/LAN change, or roster overwrite. Two hypothetical slots are a prototype interface capacity, not a husbandry recommendation.

The original compact, open-front timber shelter separates the dry roofed pad and uncovered fenced yard. A stock sliding mechanism supplies real gate collision/ordinary context; original shell, pad, rails, two troughs and bounded stores reuse existing licensed textures/materials. Player touch transfers one synthetic feed or water unit from its finite stored amount and raises the corresponding visual fill. Capacity, authorised local actor, range and state identity are checked, and rejected input cannot consume stock. The typed checkpoint interface restores only the pilot's conserved synthetic amounts; it neither reads nor writes the actual world save. It is prepared for a separate reviewed adapter, not a system for managing animals.

## Site and evidence

Footprint only by default. The first native check on `6810759` refused the original `(-299,817)` metres XZ (existing body and measured y spread 33.967–35.444 m); no object was placed. Tested alternate candidate is limited to `(-291,841)`, same 6.8 × 6.6 m footprint. It is within the existing source plateau and procedural plant-root exclusion. It sits at least 6.7 m in z from an old fixed tree root and beyond the old rear fence. No content moves if both fail. The existing west rear fence at x≈−290.2 and old home gate/garden-to-road lines east of it remain untouched. [#38](https://github.com/Khayom1/orom-game/pull/38) Bogiston candidate bays at (−242,756), (−227,754), (−262,841), (−267,759) and the two #40 infill bounds are explicit exclusion controls; this does not merge them. The fixture refuses the site if the actual Main stream, dry ground, geometry or verified family/route constraints fail. It exercises real ordinary input, gate rays, standing/entering and two stock transfer actions without replacing the original context system. Baseline goat state and household state are compared before/after construction. Only after a clean footprint-only receipt may the same exact fixture be rerun with `-- --place-reviewed-pilot` to stage the prototype. No production scene hook or handset verdict.

Run in a disposable imported copy, fresh baked assets, external isolated HOME:

```sh
godot --headless --path . --audio-driver Dummy --script res://tools/bake_settlements.gd
godot --headless --path . --audio-driver Dummy --fixed-fps 60 --script res://qa/livestock_shelter_test.gd
```

## Provenance

[IFAD's Tajikistan country profile](https://www.ifad.org/en/w/countries/tajikistan) and [FAO's Tajikistan appraisal](https://www.fao.org/fileadmin/templates/tc/tce/pdf/Appendix_7_Tajikistan_Appraisal.pdf#page=55) describe seasonal smallholder flocks and the winter fodder constraint. Finite winter stores and sheltered feed/water access are original game interpretations of that need, not a measured house in Tajikistan, real-world capacity data, or a replica of a particular enclosure. Geometry is first-party procedural, not downloaded; original materials reuse existing licensed project textures. No new external assets or runtime services.

Before integration, review this exact site alongside the final site/car/family catalogue, seed the owner-approved real animal inventory and state migration, validate behaviour/observation under normal gameplay, and re-run Android and native readiness gates. This pilot alone completes neither the 12-household request nor any device acceptance.
