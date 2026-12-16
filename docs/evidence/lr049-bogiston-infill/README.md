# LR-049 · Two real house links on the existing Bogiston terrace

These two original, streamed side-row homes are at **(−279, 34, 800)** and
**(−221, 34, 800)**. Their entrances face the old spine and their foundations
occupy the gap between existing homes, not the old terrain, road, service,
parking shoulders or resident registry. They have a real shallow physical
threshold apron, open entrances, forward roofs, separate living and sleeping
areas, usable normal player seats and collidable bed/furniture. No counterfeit
bed interaction or extra running NPC is implied. The inherited Bogiston
settlement owns their lifetime; no extra resident instance, AI/navigation task,
physics body type or simulation node for an unloaded site.

The module checks the known dry, flat terrace before creating either plot.
Pure calculations on 12 source grid vertices per plot found underlying
height 34.00 m, nearest road-edge clearance **6.74 m** at both, and nearest
stream distance 142.98 m west / 90.14 m east. The ordinary Main-scene test
checks actual terrain/support independently. No changes to the old
`RuralLayout` positions or world bounds. The four planned Bogiston fleet
bays in [PR #38 at f5a17e6](https://github.com/Khayom1/orom-game/pull/38/commits/f5a17e69f716eb12f6d90bfa97c8aa8c53fa79e8)
evaluate at z754, 756, 759 and 841, at least 33 m away along z alone from the
reserved z792–808 infill. The combined playing candidate should recheck this
after any later parking changes; it is not part of an authorized release.

Physical axes / render decisions are original interpretations informed by
Tajikistan's [Ergashboybacha Ethnographic House Museum](https://www.mvd.tj/1096-ergashboybacha-ethnographic-house-museum.html)
(29 Sep 2020; useful domestic room/porch, local stone, plaster, timber) and
[Godot 4.6 collision shapes and performance](https://docs.godotengine.org/en/4.6/tutorials/physics/collision_shapes_3d.html).
Nothing copied from a museum, stock image or proprietary model. Existing
repository materials and licensing stay; new mesh nodes batch the shell
and furniture in only two mesh instances per home, no extra lights or
custom dynamic collision. This is a CPU/GPU budget choice, not Android FPS.

## Reproduce in an isolated checkout

Prepare the same engine and existing imported assets normally used by
Android CI. No new asset fetch or bake dependency for the infill.
`game/rural_home_plots.gd:PLOTS` supplies both the actual physical spawn frames
and the real-home identity contract. Existing family relationships,
signed-reference world and user saves are untouched.

```sh
godot --headless --fixed-fps 60 --path . --script res://qa/bogiston_infill_test.gd
python3 -B -m unittest discover -s tests -p test_population_roster.py -v
python3 -B tools/check_population_roster.py
python3 -B tools/check_population_roster.py --require-all-homes
```

No merge, signed candidate, rendered Android comparison, physical phone
performance or simulation for the two additional families. Existing NPC
IDs and schedule persist in their original systems; a new home binding alone
must never activate a new NPC.

## Verified evidence on the isolated #28 lineage

Godot 4.6.3 official Linux headless, fixed 60 Hz, **20/20**, with no runtime
errors. From the original road, one continuous player scenario verified both
new sills and actual support, covered interior, bed collision, physical
sleeping-alcove access, live regular sit/stand and return to the original road.
Maximum continuous physical stride: **0.0394 m**. Both meshes measured 1,142
indexed triangles and 23 primitive box shapes per home; the existing three
Bogiston houses, ten existing door identities and all twelve existing rural
resident records remained in their old v1 registries. No roster members
were activated, and no phone/device FPS claim is made.

Only `household_p021→bog_infill_01` and
`household_p022→bog_infill_02` changed in the roster. **11 of 40 families**
(47 authored identities) have home links. **29 families / 112 identities**
still await actual placement. The 18 standard-library Python assertions
passed; strict all-real-home mode still refuses the missing 29. All 18 old
profile records from the original v1 roster and the aggregate 159 authored
identities remain unchanged. Existing homes are not synonymous with new
live NPCs.

| Evidence | SHA-256 |
|---|---|
| `game/rural_world.gd` | `24417cc0b01a464912550a654c20a935ae649159109c639d484b90e7686efb87` |
| `game/rural_home_plots.gd` | `550484101989a7cff60e2fa9558b0bf0c6e75db3279bbfcb04379ccc2078ea47` |
| `qa/bogiston_infill_test.gd` | `af8a0dd8c512b95e73acff1fdcf7346edb5171fa6152d995a71c6dc37b29dea3` |
| Native fixture log | `9c69ef702fc84d8b0bbbd9e62b279696b8142a972c4cd033523e58a3466c68c9` |
| Current post-link roster | `31a502f2d08715d2af52ce2b4354905d59e54dc4de2a26be033cdb702898ab2e` |
