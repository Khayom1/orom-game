# LR-049 · Authored rural population registry (v1)

This is original fictional game data, validated against the settlement and
resident source. It is **not** a list of real children or residents, imported
demographic microdata, or a claim of a completed population system.

## Initial source receipt (PR #28)

The original unplaced-roster results below are historical. For current bindings and exact hashes, see [Bogiston infill](../lr049-bogiston-infill/README.md) and run the checker on your exact checkout.

| Category | Households | Authored identities |
|---|---:|---:|
| Bound to current source homes | 9 | 37 |
| Awaiting real plots and house construction | 31 | 122 |
| Total | 40 | 159 |

Includes 45 children aged 6–11, 30 adolescents, 71 adults and 13 elders,
with 3–6 members per household. Family records support parents with children,
one-parent households, grandparents caring for grandchildren, multigenerational
households and adult siblings sharing care. Where both a child's parent and
another guardian are present, both relationships can be recorded. Repeated
first names are allowed; immutable IDs identify people.

Existing layout anchors come from `game/village_layout.gd:HOMES` and
`game/rural_layout.gd:VILLAGES`. All 18 original village/rural resident profiles
(from `game/village_residents.gd:PROFILES` and `game/rural_profiles.gd:PEOPLE`)
retain their exact IDs, Tajik names, homes, relations, voices, models and other
profile fields. The 19 *additional* people assigned to these nine homes are
not running NPCs yet. The legacy source files are unchanged. Existing beach
and non-household characters are out of scope.

## Consumer contract

- Read [the roster](../../../assets/population/roster.v1.json) as UTF-8 with
  `schema_version: 1`. Key by `household.id` and `member.id`. Persist these
  IDs, not row order, first name, age, mesh, position or role. Never reassign
  an existing legacy ID or reuse the ID of a removed character.
- `home_binding.state = existing_home` supplies a real `home_id` scoped by
  `site_id`. Validate layout ownership and the loaded settlement anchor
  before resolving any movement or placement. The strict checker verifies
  declared home links, not doors, beds or navigation reachability.
- `awaiting_placement` supplies only an immutable planning `plot_key`, **no
  position, building or active prop**. Plans: 11 new Sarband homes, 10 Bogiston,
  10 Chashmasor; placement may redistribute without changing identities.
  Never spawn at `Vector3.ZERO` or use another family's house as a fallback.
- Family edges are `[kind, from_id, to_id]`. `parent_of`, `grandparent_of`
  and `guardian_of` point from the adult to the relative; `partner` and
  `sibling` occur once per undirected edge. Known siblings/grandparents can
  also be derived from recorded parent edges. Guardian is a game-care
  relationship, not a real-world or legal claim.
- `age_years` and `life_stage` support casting and age-appropriate rig selection.
  V1 does not assign new models, voices or skeletons. Do not infer clothing,
  gender or rig from a person's name. Use `legacy_profile` for prior voices,
  meshes and behavioral settings; preserve the current runtime until opt-in.
- `day_role` and `routine` are authored intents, not events that have occurred.
  Routine slots are `[minute_of_local_game_day, activity, target_kind]`.
  Hold a slot until the next one; minute 0 begins at home. Learning, play and
  family intents are age-appropriate; minors get no work intents. A resolver
  must bind real reachable `school`, `workplace`, or `community` anchors
  and a calendar. If unresolved, keep the ordinary safe home routine;
  do not invent a trip or teleport. School slots suggest shifts, not quoted
  real timetables. The roster does not wire NPC counts, saves, LAN, rendering,
  audio, animation, routing, or offline simulation.

## Why these choices

- [TAJSTAT / Ministry of Health, Tajikistan DHS 2023](https://dhsprogram.com/pubs/pdf/SR292/SR292.pdf),
  household composition: age diversity reflects a youthful population, without
  reproducing survey proportions or implying that every small household is
  representative. Three to six per household is a game specification.
- [UNICEF Tajikistan, Situation Analysis of Children (December 2025)](https://www.unicef.org/tajikistan/reports/situation-analysis-children-tajikistan)
  supports modeling family, education and play separately and accounting for
  barriers and variation across rural areas. No uniform timetable is assumed.
- [World Bank, Building Resilience Across Tajikistan (April 2024)](https://www.worldbank.org/en/results/2024/04/05/building-resilience-across-tajikistan-for-a-more-inclusive-economy)
  reports rural agricultural production, storage and market support. Its
  [Women's Economic Empowerment announcement (May 2026)](https://www.worldbank.org/en/news/press-release/2026/05/01/tajikistan-boosts-entrepreneurship-and-jobs-for-women)
  supports including women in varied economic roles, not simply subsistence
  chores. Orchards, cold storage, repair, education and other roles are design
  intents, not claims about individuals or percentages in named villages.

Sources consulted 2026-12-16. Nothing copied from private or public household
registers; the new names and family combinations are authored fiction.
Original repository character attribution, asset licensing and saves remain intact.

## Initial check results

```sh
python3 -B -m unittest discover -s tests -p test_population_roster.py -v
python3 -B tools/check_population_roster.py
python3 -B tools/check_population_roster.py --require-all-homes
# On original PR #28: exited 1 because 31 families had no valid real home yet.
```

17/17 isolated Python cases passed (including duplicate IDs/keys, changed
legacy homes/voices, false plot placements, dangling kin edges, minor work
and invalid schedules). Two separate CLI runs were byte-identical. Data
SHA-256 `b83465dfd0327248e01bb24220acce112fe0ed02b1c6f36ddfc160f5b5299643`.
Strict home-link exit 1 is intentional and does not approve LR-049.
No native build, render, device FPS, APK or production promotion was made.
