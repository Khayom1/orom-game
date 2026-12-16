# LR-049 · Shared midday rest for an existing household

At Bogiston, Said and Zebo now use separate existing porch seats for the
shared family break after their morning garden period on a dry day. This uses
the existing `family_time` action, the same two identities preserved in the
[v1 roster](https://github.com/Khayom1/orom-game/pull/28), not a new resident.
The selection does not override the existing hunger, shelter, fatigue, fear,
family, work or ownership rules. If the preferred seat is already reserved or
blocked, the normal indoor fallback applies.

The new rule is a pure identity/time/goal check. Main still uses native streamed
terrain and the same navigation, capsules and sit animations. In the distant
simulation, contact across a wall is still denied: both must actually arrive
and sit at their distinct porch goals before the existing social timer records
this meeting. No extra bodies, pathfinder passes, scene geometry, resources, save
fields or network message types. The preferred goal IDs already exist in the
persistent and network contracts. There is no attempt to spawn anyone from
unplaced roster households.

Tajikistan's [Ergashboybacha Ethnographic House Museum](https://www.mvd.tj/1096-ergashboybacha-ethnographic-house-museum.html)
describes courtyard and veranda as usable domestic space. Here those elements
inform an original household break; the exact family, clock window and activity
are fictional game design, not a claim about general practice.

## Reproduce

Use the same imported/baked assets as the normal Android pipeline. Launch
private headless Godot 4.6.3 and test the normal scene with a controlled game
clock, no fake teleport of any resident:

```sh
godot --headless --path . --script res://qa/rural_household_schedule_test.gd
godot --headless --path . --script res://qa/rural_life_test.gd
```

The dedicated fixture uses a single initial witness location, real native
resident/walker controllers, the three actual climate samples and the genuine
save validation. It checks normal garden arrival, physical strides to the
porch, both occupied goals, game-camera visibility (frustum and obstruction
ray), social contact and existing rain shelter. Headless camera visibility is
not a rendered Android recording. Phone FPS, live handset provenance and the
larger-world/candidate integration gates remain separate.

### Verified isolated Main result

Godot `4.6.3.stable.official.7d41c59c4` on Linux, headless;
`OROM_HOUSEHOLD_ROUTINE_OK` **12/12**. At the dry morning clock both residents
reached their original garden destinations. At the dry midday clock they
walked 8.405 m (Said) and 9.169 m (Zebo) to the original porch seats;
maximum horizontal displacement per sampled physics tick was 0.0342 m.
Both arrived seated, camera targets were unobstructed, and the ordinary
social clock recorded a conversation and gaze. The unmodified v1 state
validator accepted all twelve original resident keys. In a real rain sample,
both resumed local walking and reached their original indoor sofa goals.

Exact tested file SHA-256:

| File | SHA-256 |
|---|---|
| `game/rural_life.gd` | `544e55bee10a100a0136b416f828110218a79bd6420473244bdd8e02e4cee32e` |
| `game/rural_household_schedule.gd` | `0c05df1ce8d944edfe04fd9d63abfdcf7cf9936006bb90ad6d5dcbf6c708a09c` |
| `qa/rural_household_schedule_test.gd` | `51e2b0deecb28c3cefe370e0b9b155830951bef2d38fccaa4373d589ebe22ba2` |

Local sample log digest `741c10b9386881bad3d95eb3570c0d6d02da0e26301c218c1eee562f0e473aa2`.
No imported assets, user data, downloads or signed packages in this draft.
