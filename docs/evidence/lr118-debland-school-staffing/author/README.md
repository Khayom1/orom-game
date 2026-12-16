# LR-118 · Débland school staffing and attendance source proposal

**One detached, executable fictional policy within J2 civic work.** There is no operating school, named staff appointment, enrollment, actual arrival, classroom assignment, grade or change in OROM. No roster, family/bed, profile, save, scene, gameplay, native terrain, J3, J4, workshop, bakery or clinic changes.

## Decisive source facts

- The proposed **Мактаби Дебланд** is in Débland, stable stock village ID **chashmasor**, not Bogiston/Чикал. The [detached source cut](https://github.com/Khayom1/orom-game/commit/6d1e63b2bcab3c3ec841af2a341c4b5839821be7) puts its root at **(251, 92.025, 1530)**, door at **(253.55, 92.025, 1530)**, board at **(247.53, 93.635, 1530)** and original stock gravel link at **(268, 92, 1530)**. Its authored board preview uses the half-open 08:00–15:30 game-minute window, not an active school calendar. The proposed terrain shape's [v1.3 handoff](https://github.com/Khayom1/orom-game/commit/24e8d79a49f5cec8d5fde2e818096d54e4fc641b) is a passive and unmounted source scope of 33 mask-1 terrain samples in two cells, not an all-layer route nor attendance. Both older author and peer replays stay separate and are read back exactly. Original wall/Continue, ground and placement holds remain.
- Exact a627ebdb roster: **26** local study labels, ages **6–17**; **15** child and **11** adolescent. **19** AM and **7** PM templates. Of those 26, six belong to three homes already present in #90; 20 remain awaiting placement. **None** has a stock pupil actor or a verified school enrollment. The four student bed entries in proposed p033/p034 housing are retained as separate held source facts, not adopted or converted to current beds, school eligibility, transport or residence evidence.
- There are **zero** teaching labels in the school village. The five global adult teaching labels are **three Sarband and two Bogiston**. Гулнора exists in Sarband’s stock home_03, not in a verified Débland job. The other four are unplaced in the pinned roster. Without an independently approved assignment and schedule, no worker, substitute, on-duty presence or staffed class is asserted.
- The roster templates alone say AM 07:45–13:00 / PM 12:00–18:00. Their overlap with the draft board window is AM **08:00–13:00** and PM **12:00–15:30**. The 12:00–13:00 overlap is flagged as unresolved, not invented parallel classes or one double-booked teacher. No breaks, weekly timetable or days of closure were invented. Unknown closure or weather and explicit pause/blocked apertures refuse scheduling.

## What the policy actually runs

The engine-free evaluator derives only relevant fictional IDs from the exact hash-pinned roster bytes. A supplied name, age override, another school/household, mismatched study template, duplicate record, role collision, a minor as teacher/substitute or unknown worker is rejected. Reports cover at most eight explicitly supplied records with no new demand. A claimed arrival, even for the right age and original household and even with structured good-looking route inputs, cannot confirm attendance. A remote teaching label or an allowed existing home never becomes a substitute. No actual school person is promoted from a roster label.

Hypothetical access is reviewed separately: same frame, ready before that frame, distinct synthetic body/shape IDs, both 2 m LOD0 visual-and-physical cells (15,24)/(16,24), exact radius-12 cover, at most 38 m actor distance and 4 m observer drift, stock weather shelter thresholds, and known aperture. Even when all supplied fields agree, the answer is still dry evidence without authorization to move an actor or a minor. The detached callback guard distinguishes exact owner, school, source cut, epoch, frame, game day and the actual in-memory stamp object. Changed/duplicated context, last-read switches, nested use and provider errors withhold the projection. It is not an atomic native context or a guarantee against hidden changes restored within a callback.

## Reproduce

```sh
python3 -IB verify_school_pilot.py --selftest | cmp - source-replay.json
python3 -IOB verify_school_pilot.py --selftest | cmp - source-replay.json
```

Exact #90 local Git object store, the archived detached plan/peer, shape v1.3/peer, exact roster and held housing facts are required. The deterministic replay includes all **1,440** game-minute inputs, explicit weather/access and scope negatives, and an affirmative *reference-only* case. The lower-level shape source fixtures remain inert; no actual profile or game is opened. Author worker: parent-selected GPT-6.3 Astra / Persistent, not an independent backend attestation. Owner LR-118 exact cut and J2 acknowledgement are recorded in the handoff. This package still needs independent review and does not authorize later operations.
