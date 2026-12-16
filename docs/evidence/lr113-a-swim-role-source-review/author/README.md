# OROM · water ownership v1.1: precise local role, actual source limits, inert fixture

This is an isolated GDScript classifier proposal and reproducible source receipt, not a stock or playable build. Pinned stock controller and map source were read, not executed or changed. No live game, project scene, profile, save, repository write, shader, camera, input, native engine, CI, APK or physical phone was used. Independent v1.1 review and all native integration are held.

## Exact correction, not a new swim implementation

OROM #90 already distinguishes authored water membership, shallow wading, buoyant swimming, and return to shore. As before, existing swim entry requires depth ≥1.24 m and body immersion ≥0.94 m; retention requires depth >1.03 m and immersion >0.66 m. Exact lake limits and the original ordered 20-point stream are unchanged. The real historical LR‑004 test receipts at 0 m and 80 m stay historical, and this is not a report that a real player or an actual collider experienced the pitched-origin discrepancy. The old exact source-only freeze and its independent source review are preserved.

The v1 independent replay reproduced a local NPC accepting feet at 46° under the Player's common 48° predicate. Exact #90 configures Player 48° / 0.29 m capsule radius and NPC 45° / 0.30 m capsule radius. V1.1 normalizes the almost-unit evidence direction before comparing its vertical component with the relevant role's physical angle reference. Exact equality is inclusive in this pure scalar policy. Off-axis and near-threshold scale controls explicitly disprove merely comparing the raw Y component. Both roles keep the existing **0.29 m conservative evidence footprint** and 0.08 m vertical offset cap. The NPC's 0.30 m capsule radius is a distinct pinned source fact, not a change to the footprint, a claim of actual NPC clearance, or a contact verdict.

The role must accompany packet stamps (recipient, world, epoch, tick, origin) and historical state. A pending NPC receipt cannot fill a Player's next frame or vice versa, even if an otherwise valid new frame and its two rows are retagged coherently. A fresh tick zero can start an inert fixture; a nonzero start with no history requires a **separate exact-shape detached fixture-start row**, bound to the same role and sample. A fixture-start and continuation cannot be combined. Existing roles are never inferred from receiver names. An explicitly repeated, identical synthetic start is intentionally deterministic. None of these caller-minted values authenticate a producer, stop arbitrary cross-session resets, or prove live replay protection. Legacy history schema is held rather than silently reused or migrated.

## Water and bridges are not current support

An eligible fixture sole can select a decision bed only for that matching upright role and sample. Unproved, tilted, steep, out-of-footprint or stale soles, replica poses and loose/held entities cannot replace the genuine authored bathymetry witness. The fixture still cannot authenticate the bathymetry scalar: an eventual native integration would need to bind it to the current exact query on Rural.height, not Rural.walk_height.

The **upper creek deck at (420, 86.9, 1472.5) is deliberately synthetic**; the source water there is 84.5 m and no authored bridge deck exists there. In separate read-only checks, exact source bridge layout corroborates the three authored valley/lower/shore deck centers, over distinct stream levels. Neither a layout location nor a support fixture tag establishes current native floor contact, collision registration, streaming, NPC presence or clearance.

## Repeat the portable evidence

```bash
set -e -o pipefail
sha256sum -c SHA256SUMS
python3 -IB verify_swim_ownership.py | cmp - source-replay.json
python3 -IOB verify_swim_ownership.py | cmp - source-replay.json
```

The report includes 488 unchanged water-reference points, the complete eight-point source route, the older pitched Player/NPC comparison, 176 per-role angular cases, 72 footprint cases, and late/history/role negative controls. There are 735 regular controlled frame evaluations in the verifier, plus a direct NaN control and exact v1 replay comparisons; 8,728 total counted structural and portable checks. GDScript grammar and portable arithmetic do not certify binary32 native edges, solver timing, native contacts, hardware, profile behavior or visible splash/shoreline rendering. Motion, contact-effect, writes and live authority flags remain false. Shoreline visuals/foam and input/camera remain separately owned.
