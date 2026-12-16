# LR-068 · Fictional household histories and identity continuity

This original Tajik-language history layer is authored on exact [#71](https://github.com/Khayom1/orom-game/pull/71) `7de8fdde1c7f80f6a9ca4177cd9a01a1ff213444`, canonical roster SHA-256 `5300955f10f1633bb2cea3ec9b99abe8e2cbcda4503ef74763f761ec2c6f8298`. It supplies distinct prior experiences for **40 fictional households** and an individually written perspective for each of their **159 authored residents**. It adds 80 ordered memory beats and 80 typed, advisory prompts. **It is not loaded by the game, is not a calendar, has no new schedules or possession claims, and neither activates a person nor supplies a real household/asset.** Twelve existing real source-home links are referenced as provenance only; 28 remain deliberately unplaced. Neither the #70 property ledger nor #61 livestock data is changed.

## Cultural and geographic grounding

All passages are original fiction. Sources informed feasible subject matter, not personal names, biographies, households or supposed real locations of these fictional settlements. Work, education and competence are not assigned solely by inferred gender, age or village. Young residents have their existing study role and age-appropriate recollection/preferences, not invented wage jobs. The old name table, families, jobs, ages and rights remain canonical.

| Primary context, checked 2026-12-16 | Limited use here |
| --- | --- |
| [Tajik Ministry of Internal Affairs: Ergashboybacha Ethnographic House Museum](https://www.mvd.tj/1096-ergashboybacha-ethnographic-house-museum.html), 29 September 2020 | An example from historical Khujand of timber, shaded transitional spaces, garden and courtyard; prompts material or shared-place memories. Its historical spatial patterns are not generalized into universal roles or a specification for OROM. |
| [FAO: Tajikistan home-based nursery project](https://www.fao.org/in-action/fao-turkey-partnership/projects/project-detail/en/c/1364840/) | Regionally credible fruit/nursery matter for varying observation and handover stories; not an endorsement of a specific farm or lot. |
| [FAO Small Family Farm Team country outlook](https://www.fao.org/family-farming/detail/en/c/1128092/) | Combined rural livelihoods and household learning contexts, not household statistics or employment changes. |
| [UNESCO: Chakan embroidery](https://ich.unesco.org/en/RL/chakan-embroidery-art-in-the-republic-of-tajikistan-01397), 2018 | Tajik decorative stitching and craft learning as thematic context, not a copied pattern or assumption that every family practices it. |
| [UNESCO: Oshi Palav](https://ich.unesco.org/en/RL/oshi-palav-a-traditional-meal-and-its-social-and-cultural-contexts-in-tajikistan-01191), 2016 | Shared food and past discussion memories, not commercial food rules or daily behavior. |
| [UNICEF Tajikistan: school-curriculum climate diagnostic](https://www.unicef.org/tajikistan/reports/climate-change-education-tajikistan) | A credible context for school-age observation of weather, place and clarity of an explanation. It is not a source of individual education records. |

The pinned game dictionaries and marker lists anchor every event to its family's actual fictional site context: Sarband village/teahouse, Bogiston site/bakery/orchard/farm, or Chashmasor site/workshop. The service alias comes from the existing site's community/service declaration. A reference is **not** permission to route there or evidence of a new place like a school, a vehicle, a workshop belonging to a family, or a new home. No literal coordinate, assignment, job time, dwelling claim, illness, real person or historical incident is sourced out of context.

## Reader contract and checks

- Each history uses the exact canonical household and resident IDs, location and home-link metadata. All age/role/stage copies are assertions against the canonical roster, not replacements. The selected kin reference must be an existing canonical edge of that exact household.
- The two dialogue-era beats use `years_ago` measured back from a shared **fictional relative present**. A positive offset and strictly earlier-to-later order are required. An actor must have been at least four at that beat and be from the household; prose does not set the simulated date. Both facts and perspective text remain local-authored strings.
- A future reader can join the stable `planning_hooks[][resident_id,memory_id,intent]` to existing IDs. They are suggestions like asking a question, looking at a pattern or recalling a food tradition. A consumer must independently check applicable roles, timing, travel, weather, eligibility, runtime availability and authorization. No priority, lease, visit, animal, work, spawn, route, move or clock instruction can appear here.
- The standard-library checker checks existing source IDs/places and refuses mismatched roster bytes. If a future roster/placement deliberately changes, re-review that linkage and update the explicit source pin before using the asset. It rejects unknown fields, non-household references, unsuitable dates, duplicate normalized prose, wrong demographic snapshots, unsupported geography or intent, and invented active home status. Exact-key validation is not a semantic classifier; narrative taste and full cultural nuance still benefit from independent review.

```sh
python3 -B tools/check_household_histories.py
python3 -B -m unittest discover -s tests -p test_household_histories.py -v
```

No production scene, pipeline, calendar, save, existing roster, external asset ownership, API, device, or signed-build work is part of this draft.

## Independent language/identity correction

The initial reviewed head `2d9593cde48d048c259b85fc0a5fd99de6ec0fc5` preserved all 40 identity joins but missed ten already-named actual participants in its structured event records. Added exactly those canonical IDs to the corresponding events, restored the canonical spelling Шабистони, and corrected a small set of copy errors. Made one prospective description of children generic to avoid claiming they were original witnesses. No date, event ID, current household, ownership, asset, planning hook or new fictional fact added. The other 24 household sections stay byte-for-byte. The checker now refuses explicit local witness-name tokens missing from the corresponding actor list and rejects a changed canonical name spelling; these lexical tests are not semantic guesses about implied people.
