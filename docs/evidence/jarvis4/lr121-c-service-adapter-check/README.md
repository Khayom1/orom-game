# LR-121 C · Service availability integration-readiness probe

An isolated native read-only **probe**, not a live adapter or service
implementation. It emits only Tajik display messages, an existing blocked
C status hint, and a separate read-only diagnosis flag. The frozen C
mock is unchanged. None of these inputs may select its enabled
`workshop_ready` demo or turn on a civic service.

## Source facts

Read-only #90: `b4b69a392ca76e466fcdce5cdce02d6bed38a5a1`, tree
`c22088d6472efbd1a9651ac522fd330dc6aa524b`.

- `game/rural_layout.gd:24,30` (blob `9365c7a890a4db64a0b497e1300f4cdf64c15c48`)
  assigns Bogiston bakery/shop and Chashmasor workshop/teahouse site
  roles. `game/village_layout.gd:29` (blob
  `51d23fb132b98c6f70a0fb399bcb321d4ed03a45`) labels the Sarband teahouse.
  These are authored site roles, not staffed or functioning-service claims.
- `game/rural_life.gd:211–212,447–456` (blob
  `cc3825b8d62d5815b484ffdf8ab3e0f6f71df3e5`) keeps scheduled hours
  separate from a generic staff signal. For the latter it accepts several
  roles, including mechanic **and tea host**: generic `open` and
  `staff_present` therefore cannot prove that a mechanic is at work.
  The stock service request at lines 458–487 performs actual bread or
  tea effects, not a vehicle repair API. No method here calls it.
- Exact [J2/J3 boundary replay](https://github.com/Khayom1/orom-game/tree/c328129d8aadfc373ac56bed4e9bca615881ae2a/docs/evidence/lr119-workshop-civic-boundary)
  at `c328129d8aadfc373ac56bed4e9bca615881ae2a`: `civic-replay.json` blob
  `19122b37e1405a25b22e6e995812695c8a72bf9f`, `boundary-replay.json` blob
  `d1ec2ec379312512696d03dff8a246fa50cd11f1`. Its exact tea-only witness
  reports generic ready/open/staff-present while the mechanic is on break.
  The specialized J2 result is held. The boundary separately rejected
  making a new quote and starting an old one when availability was
  unverified or hours were open without a mechanic. It records no live
  safe bridge. The nominal mechanic at the assigned anchor is a
  **synthetic inquiry candidate only**, not authorization.

The fixture file retains 36 corresponding non-identifying fields from the
published evidence. These were compared field by field against the two
pinned records and generic witness (where `id` is normalized to
`site_id`). The closed case is tested separately against the stock formula
and J2's named `hour_17.5: closed_hours` witness; the constructed test
vector is not a real host status record.

## Handoff map

| Observed evidence | Frozen C display hint | Admission |
| --- | --- | --- |
| Site role only; unknown/malformed/contradictory source; unverified clinic/school | `hours_unknown` | `CLOSED` fail-closed, not a claim about actual hours |
| Generic positive signal or positive **source-only** J2 mechanic sample | `staff_unknown` with a separate informational source message | `CLOSED` until an independent live producer is accepted |
| Explicit observed schedule closure | `closed` | `CLOSED` |
| Known hours with observable absence; exact tea-only/mechanic-on-break witness | `no_staff` | `UNSTAFFED` |
| Stale snapshot or exact stale source reason | `authority_stale` | `CLOSED` |

An independent current diagnosis flag keeps **informational** diagnostic
choices visible even when admission is held. It cannot enable anything.
The probe always disables quoting, start, booking, payment and saves; this is
true even when supplied forged positives, named stock sites or a nominal
J2 record. It accepts only small redacted fixture shapes; it does not
perform live identity, freshness, scheduling, occupancy, pose, approach,
authorization, repair, save or network checks. `current_sample` is merely
a fixture label. A real integration requires separately verified producer
authority and a host decision; it is not implied by this probe.

## Run the isolated verification

From the repository root, with a local Godot binary:

    slug=lr121-c-service-adapter-check
    runtime="$(mktemp -d)"
    export XDG_DATA_HOME="$runtime" XDG_CONFIG_HOME="$runtime" XDG_CACHE_HOME="$runtime"
    godot --version
    godot --headless --path "tools/jarvis4/$slug" --script "$PWD/tests/jarvis4/$slug/test_probe.gd"
    sha256sum -c "docs/evidence/jarvis4/$slug/SHA256SUMS"

Observed: **2,272 checks passed, 0 failed**, exact Godot
`4.8.stable.official.6b1d9928d` headless. Includes the tea-only
counterexample, contradictory/malformed flags, freshness, a generic truth
table, and preserved read-only diagnosis with immutable source records.
No rendered UI, 4.6.3 runtime, real game, A35, APK or CI was run.
