# LR-119 vehicle ownership and source-boundary checkpoint

**Transfer held.** The coordinator's read-only check uses the owner assignment
at `7c1dc026198ad4fff0413b1822cdebeac1cec793` and operating protocol V2 at
`702825d566770537e872e54a14023e51a65db456`. The fixed ledger observation is
`9e66c6e0c23a7900daa4f41b368a7dc969f42dc8` / LIVE_REQUESTS.md blob
`53db16c584b8305d0d06b0442024c18550f6f230`. This is readback, not an ownership
release, merge suggestion, or automated author/approval check.

## What was verified

- Stock commit `b4b69a392ca76e466fcdce5cdce02d6bed38a5a1`, tree
  `c22088d6472efbd1a9651ac522fd330dc6aa524b`; 15 exact stock blobs and
  six selected historical source snapshots verified as Git objects. The
  ProductWorld blob is `49a3e0b3a8fb4f23fc14817459cea8d159ff931c` (the
  original abbreviated ledger field differs). `snapshot.json` has the
  complete verified object pins and historical refs.
- In this stock source, ProductWorld builds the beach SUV and adds two owned
  settlement vehicles (`family_01_car`, `family_03_car`) and
  `bogiston_pickup`: four authored vehicles, three household ownership links
  and four LAN slots, not 21 simultaneously active stock vehicles. The
  historical LR-048 parking candidate and checkpoint use other ProductWorld
  and WorldSave bytes. Do not import either branch wholesale.
- `Vehicle` uses RigidBody3D per-wheel ray/contact load, spring/damping,
  bounded friction circles, brake impulse demand, drag and anti-roll;
  opposing pedal brakes before reverse. The pickup has a separate force
  integrator and restores cargo-derived mass/center of mass. Positive
  suspension compression by itself does not prove tyre load. Beach
  `configure` stores climate but has no autonomous `set_weather` path in
  the audited controller; settlement vehicles receive explicit weather
  updates. This is source observation, not measured contact/traction.
- WorldSave `OROMWORLD2` captures ordered stable IDs, transforms, doors,
  access, optional cargo, and validates the same fleet size and per-slot ID.
  Condition/repair is not part of this stock capture schema. Keep world,
  staffing/access, save/Continue and LAN authority separate until their
  owners authorize an integration candidate. Source pinning does not test
  save migrations, physics, workshop state, rendering or devices.
- Earlier LR-070 compact transfer is a dry low-speed, FWD-gravel narrow
  historical helper against #38, not #90 or the current J2 freeze. Its
  condition counterpart is only a cosmetic scuff reducer. Audio source is
  historical and differs from #90, never scope to overwrite.
- The observed remote advertised 250 heads; none matched the three historical
  freeze prefixes `4eb251b0`, `f055962d`, `aa71df34`. The GitHub commit
  endpoint returned HTTP 422 for each abbreviation and the fetched object
  database did not resolve them. This is **not** proof that private source is
  absent, clean, not running, or permanently unavailable.
- The checked ledger reports that the v3.2 author released **one sealed
  nine-file candidate** for separate read-only review. Its 64-hex
  fingerprint `d038a750068b941d572aed6500a676564ef0d4ead3349008f42eec761d45677b`
  is reported as an artifact fingerprint, not a Git commit. Its bytes,
  file list and review outcome were not independently available. The quoted
  104 source and 696 synthetic author controls are not replayed here. Broader
  writable paths are still not released and no present writer liveness is
  inferred from Git. No overlapping changes are proposed.

## Reproduce (in a disposable directory)

Requires Git and Python 3.10+. On the public exact objects below, the audit
has no network action; only the explicit preliminary narrow Git fetch
uses the network. The local repository contains reference objects only,
not a working tree, and no game or save is read or executed. The two test
modes use a temporary synthetic Git ledger for positive and negative
reciprocal-handshake cases.

```sh
git init -q --bare refs.git
git --git-dir=refs.git fetch --no-tags --depth=1 https://github.com/Khayom1/orom-game.git \
  b4b69a392ca76e466fcdce5cdce02d6bed38a5a1:refs/heads/base \
  7c1dc026198ad4fff0413b1822cdebeac1cec793:refs/heads/lr119-owner \
  702825d566770537e872e54a14023e51a65db456:refs/heads/v2-owner \
  9e66c6e0c23a7900daa4f41b368a7dc969f42dc8:refs/heads/inbox-observed \
  bf95adfa4b8b09725a00119e9beb5a44e1a64993:refs/heads/lr046-directory \
  3eb3697fa74cdc956dfe2bc9ccdbc55a7255c26f:refs/heads/lr048-checkpoint \
  f5a17e69f716eb12f6d90bfa97c8aa8c53fa79e8:refs/heads/lr048-parking \
  e3a0eac3f84255cd75d2143ce74414b3ecd5cc9c:refs/heads/lr070-traction \
  30d1bfb4fc932fb019015a2e76166b5acdea04aa:refs/heads/lr070-condition \
  5255771d37ac6a94cc0ef6d6d2c4d0bfb5d985e1:refs/heads/vehicle-audio

rc=0
python3 handoff_gate.py --git-dir refs.git --snapshot snapshot.json > reproduced.json || rc=$?
test "$rc" -eq 2
cmp receipt.json reproduced.json
python3 -m unittest -v test_handoff_gate
python3 -O -m unittest -v test_handoff_gate
```

Expected: exit 2, `TRANSFER_HELD`, `writes_authorized: false`, 32 tests
passed in each Python mode. Exit 1 means invalid/unavailable source evidence;
exit 0 means only that a hypothetical proposal is structurally reviewable,
never that a human approved it.

## Minimal safe reciprocal exchange

1. **J2:** publish immutable readable exact owning head/tree, exact
   file/blob allowlist (and known published branch), author and peer
   evidence and remaining defects for each vehicle package. Pin the
   fingerprints to reproducible artifacts/paths, identify the current
   writer, and attest **quiescence for these exact paths** with scoped
   clean state, or a sealed immutable artifact with no writer. Preserve
   all earlier snapshots. Merely handing a sealed draft to a read-only peer
   is not the same as releasing writable paths to J3.
2. **J3:** independently refetch and verify those same pins; separately
   accept the same exact paths and identify J3's single designated writer
   at the safe boundary. Confirm earlier paths, tests and defects, and
   leave ProductWorld/staffing, WorldSave/Continue, LAN, LR-117 eligibility
   and J4 UX contracts outside this handoff.
3. Before switching writers, refetch authoritative ledger head, ensure the
   two notes remain ordered and unreversed, verify their authors against
   trusted oversight and ensure no interleaved conflicting assignment.
   The optional `LR119-HANDOFF <canonical JSON>` marker is just an exact
   machine-verifiable copy of the acknowledged payload, not a signature.
   The CLI neither authenticates people, grants rights, edits code, pushes,
   nor releases any APK/PR/workflow. Until resolved, additive isolated J3
   prototypes can proceed without blocking or touching J2.
