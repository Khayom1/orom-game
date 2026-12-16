# LR-060 rural livestock and species inventory

**Validated design only.** No running livestock system, new functional pen,
persistent animal ownership, asset/model linkage or household membership change
results from this draft. The regular validator accepts the authored plan; the
functional gate deliberately returns a blocker with nonzero status.

The three sites are fictional Tajik-inspired settlements, not mapped real
villages. Their animal groups, dimensions, ranges and times are authored
engineering candidates for native checks, not agricultural statistics,
compliance advice, real-world husbandry instructions, or release counts.

## Category evidence vs. proposed availability

| Category | Primary evidence and limitation | Proposal |
|---|---|---|
| Cattle/calves, sheep/lambs, goats/kids | [Tajik Statistics V.3](https://climate.stat.tj/indicator/V.3?lang=en) and [UNICEF Tajikistan's household survey, Table 10](https://www.unicef.org/tajikistan/ru/media/5861/file/IDD%20survey_RUS%202023.pdf); the survey is a self-consumption household subset, and V.3 aggregates sheep and goats. [FAO's Tajik feed-livestock analysis](https://www.fao.org/4/aq338e/aq338e.pdf#page=17) supports broad forage and seasonal shelter context. | Core candidates: four cow–calf pairs with four **design slots** per stage; small ewe/lamb and doe/kid groups with attached dependants. No four verified breed models, stock preferences, per-village percentages or active births. |
| Chickens/chicks, domestic ducks, turkeys | [IFAD's documented rural household](https://www.ifad.org/en/w/rural-voices/tajikistan-poultry) raised all three and hatched chicks. One supported household is evidence of possibility, not prevalence or a transferable flock size. | Four planned hen/chick groups; one small separately housed domestic duck group. Turkey catalogue only until a separate site, cohort and shelter are verified. |
| Domestic geese | [Tajik National Center of Legislation, historical poultry terminology](https://ncz.tj/content/%D0%B7%D0%B0%D0%BA%D0%BE%D0%BD-%D1%80%D0%B5%D1%81%D0%BF%D1%83%D0%B1%D0%BB%D0%B8%D0%BA%D0%B8-%D1%82%D0%B0%D0%B4%D0%B6%D0%B8%D0%BA%D0%B8%D1%81%D1%82%D0%B0%D0%BD-%D0%BE-%D0%BF%D1%82%D0%B8%D1%86%D0%B5%D0%B2%D0%BE%D0%B4%D1%81%D1%82%D0%B2%D0%B5) names geese, which is not rural household observation or current requirements. | Research hold: no owner assignment or spawn. Do not use wild geese as evidence of domestic geese. |
| Donkeys, horses | [FAO Tajik historical stocks](https://www.fao.org/4/aq338e/aq338e.pdf#page=17) includes donkeys and horses. [Tajik household questionnaire](https://microdata.worldbank.org/catalog/2798/data-dictionary/F1?file_name=line_total) groups donkeys/mules, while the [UNICEF survey](https://www.unicef.org/tajikistan/ru/media/5861/file/IDD%20survey_RUS%202023.pdf) separately records horses. [WOAH working equids](https://www.woah.org/fileadmin/Home/eng/Health_standards/tahc/current/en_chapitre_aw_working_equids.htm) informs the broad shelter/rest/water requirement, not local numbers. | Candidate catalogue only. Do not force work or claim a viable stable, companion pairing, route or mounting behavior. |
| Dogs, cats | [Tajik settlement animal terminology, Article 276](https://mmih.adlia.tj/SEARCH/DocumentView?DocumentId=34208&compareid=174507) is not a rural population survey or evidence of particular guarding/cat ecology. | One proposed supervised dog and one cat with separate refuges, never production/combat animals. Their existence in the plan is a design choice, not a frequency claim. |
| Wild sparrow, mallard, white wagtail, magpie | The [Sarazm KBA site account](https://www.keybiodiversityareas.org/en/site/factsheet/21998) lists these birds. The protected-site observation is a geographic and habitat example, not proof of OROM-wide suitability, exact seasonality or counts. | Unowned reference candidates. Preserve current bird assets/behavior. Wild mallard remains distinct from the domestic duck plan and existing lake actors are not assigned a taxon by this work. |
| Other investigated animals | [Historical Tajik feed table](https://www.fao.org/4/aq338e/aq338e.pdf#page=17) records yaks nationally; the [survey instrument](https://microdata.worldbank.org/catalog/2798/data-dictionary/F1?file_name=line_total) groups rabbit/hare. Neither safely licenses an ordinary domestic placement here. | Yak and rabbit are explicit holds. The checklist is a defensible first inventory, not an exhaustive survey or authorization to claim rare/protected wildlife. |

For resource design, [WOAH cattle welfare](https://www.woah.org/fileadmin/Home/eng/Health_standards/tahc/2024/en_chapitre_aw_dairy_cattle.htm) and [FAO poultry management](https://www.fao.org/poultry-production-products/production/management-and-housing/) support general dry rest, compatible grouping, protected juvenile feed and access to usable clean water. They are not used to declare the proposed dimensions acceptable in real life. Shelter sizes, theoretical slot counts, gate widths and maximum yard radius are floor-plan checks for the game. Each group requires independent drinking water available at both shelter and day yard, dry separated rest, checks at dawn and late day, shaded day access, and a dusk return. A weather fallback stays at shelter. No free access to roads, streams or wilderness is authorized. Juveniles need an adult female same-group dam/brood guardian and a separate age-appropriate feeding slot. Feed markers have no physical diet doses or veterinary claims.

## Twelve exclusive household targets

Pinned [reviewed #40 exact roster](https://github.com/Khayom1/orom-game/blob/91f4a89b9bd76b03222dabbb6bf5aa4037acbc25/assets/population/roster.v1.json)
SHA-256 `31a502f2d08715d2af52ce2b4354905d59e54dc4de2a26be033cdb702898ab2e`. The validator uses exact household, site, home-binding
state and adult household caregiver identity; no one under 18 is assigned.
Home-linked means the **roster** has the existing home ID at this commit.
It does not mean a livestock shelter was built, or that a household is active
in the current product build.

| Stable owner | Site | Existing home registry vs. pending | Authored planned inventory |
|---|---|---|---|
| `family_01` | sarband | `home_01` registry link | 2 adult sheep + 1 young |
| `family_02` | sarband | `home_02` registry link | 3 hens + 2 chicks |
| `family_03` | sarband | `home_03` registry link | 2 adult goats + 1 young |
| `bog_family_01` | bogiston | `bog_home_01` registry link | cow + calf; 1 dog |
| `bog_family_02` | bogiston | `bog_home_02` registry link | 3 hens + 2 chicks |
| `bog_family_03` | bogiston | `bog_home_03` registry link | 2 adult goats + 1 young; 3 hens + 2 chicks |
| `cha_family_01` | chashmasor | `cha_home_01` registry link | cow + calf |
| `cha_family_02` | chashmasor | `cha_home_02` registry link | 2 adult sheep + 1 young |
| `cha_family_03` | chashmasor | `cha_home_03` registry link | cow + calf |
| `household_p021` | bogiston | `bog_infill_01` registry link | cow + calf; 1 cat |
| `household_p022` | bogiston | `bog_infill_02` registry link | 3 hens + 2 chicks; 3 domestic ducks |
| `household_p023` | bogiston | Unplaced; no invented home | 2 adult sheep + 1 young |

Total: **12 owner candidates, 11 existing registry home links, 1 unplaced home,
16 proposed separated enclosures, 48 proposed animal individuals**. The 48
include cattle 8 (4 cows and 4 calves), sheep 9, goats 6, chickens 20, domestic
ducks 3 and one each dog/cat. This is **not** the active fauna count or a claim
that 12 houses own pens today. Verified functional LR-060 enclosures and
animals activated by this manifest both remain **0**.

Keep the separately witnessed original goats and sparrows, #24 lake ducks,
and #50's Sarband decorative hens intact. #50 warm Main 22/22 (original cold
18/20 retained) is three decorative hens at home_02, not an ownership/pen or
save/LAN receipt. The future candidate family there does not duplicate,
capture, inherit or replace them. Cattle `adult_01..04` and `calf_01..04`
are proposal slots only, deliberately independent of separately authored art.

## Reproduce and remaining integration

```sh
python3 -B tools/check_lr060_livestock_inventory.py
python3 -B tools/check_lr060_livestock_inventory.py --require-functional
python3 -B -m unittest discover -s tests -p 'test_lr060_livestock_inventory.py'
```

Exact inputs through Python 3.12.16: **20/20** checks passed, including a
nonzero functional-readiness gate and negative coverage for altered roster
bytes, invented/duplicate owners and homes, young caretakers, fraudulent
active/pen claims, capacity, gates, social bonds, duplicate animal/pen IDs,
cattle appearance slots, age, water, range, routine and sources. The tests ran
from the source texts in memory without writing to the storage-blocked editor
environment. No native run or activation was attempted.

To continue: bind p023 without moving existing homes, survey actual candidate
pen sites and allocate real fenced/sheltered fixtures with measured route,
turning and water access; stage the separately accepted art/behavior resources
using these stable identities rather than inventing replacements. Confirm
ordinary visible play at all 12 households across dry/wet and daily transitions,
exactly one owner after save/reload and appropriate offline/LAN authority,
bounded active/wake costs and prior fauna preservation. Verify real phone
performance and signed APK provenance separately. This design-only schema
cannot be made deployment-ready by changing a status string or inserting a
fictional pen receipt.
