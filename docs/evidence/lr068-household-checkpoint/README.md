# LR-068 · Pure household checkpoint extension prototype

**Isolated source checkpoint. Native and independent cold roundtrip
pending. No changes to existing saves or WorldSave.** Exact roster
baseline [#71 `7de8fdde1c7f80f6a9ca4177cd9a01a1ff213444`](https://github.com/Khayom1/orom-game/pull/71).
This package cannot change a household's home, history, animal
ownership, planner, clock, actor behavior, network, or real data.

## What this can encode

A proposed small, optional **simulation-only** checkpoint block holds a
fictional game seed, a bounded `day`/minute clock, and already observed
care/schedule receipts from the current plus immediately previous game
day. Stable gameplay IDs are rechecked against the caller's existing
verified data. A receipt records a household and actor, an immutable
task ID, day and actual bounded start/end/elapsed minutes. Care additionally
identifies the approved group and its exact member animal IDs. Its
`<day>:<group>:<phase>` token exactly matches canonical decimal game day,
that group ID, and a known #75 phase (morning, midday, evening, escort
out/in). No aliases, padding, fuzzy matches or stale-token relabeling;
schedule
receipts cannot carry those claims. Per-actor intervals cannot overlap.
No name, coordinates, real date/location, balances, roles, home IDs,
inventory records, or claims about opened shelters are recorded.

Caller passes `trusted_catalog`: exact roster/inventory SHA-256 values,
seed and bounded family rows with `id`, `members`, `caretaker` and
`groups[{id, animals[]}]`. Caller, not this codec or save data, validates
roster/inventory provenance and resolves which in-game tasks/addresses
are authoritative. Canonical catalog fingerprint binds the dataset
revisions, scope and IDs; order is immaterial. Passing an arbitrary
catalog, network packet, file, or plan as trusted is invalid integration.

[Calendar #77 at `76ec2e1`](https://github.com/Khayom1/orom-game/pull/77)
and [husbandry #75 at `afd63ca`](https://github.com/Khayom1/orom-game/pull/75)
are **read-only contract evidence, not dependencies**. A clock/intent or
`state_if_completed` never counts as completed care. `append_observed`
requires a protected caller callback that confirms authentic elapsed
gameplay observation of the submitted row, not just a matching task
name. Exact current-day retries are idempotent; conflicting timestamps,
old/new/future events, duplicates, wrong people/groups/animals,
unfinished intervals and missing confirmation are refused. `encode`
is for already-authoritative in-memory snapshots, not an authority for
arbitrary hand-crafted dictionaries. The test simulates those callbacks;
this result does not mean any actor actually provided care in Main.

## Packet and legacy safety

- `OROMHH1` (ASCII), 32 SHA-256 bytes, then canonical printable JSON
  schema `1`. Hard 128KiB envelope, 40 household bindings, 640 total
  receipts and 24 per household/day; groups/actors/depth/IDs are separately
  bounded. Counts are defensive caps, not targets. The one-minute
  simulation endpoints include explicit end-of-day minute 1440.
- Checksum detects corruption, **not forgery by someone who can recompute it**.
  The exact JSON roundtrip rejects duplicate keys, non-canonical encodings
  and permissive parse variants even if checksum is recomputed. Caller
  can supply a privately known minimum checkpoint stamp to reject stale
  packets; no floor means structural integrity only, not anti-rollback.
- Resolve one day forward at a time. Leaving the two-day window requires
  explicit acceptance and returns the retired records to the caller; the
  codec never silently deletes retained historic receipts. Long-term
  household history and planner-specific state are separate domains.
- `open_extension` does not read or write a world file. An omitted
  extension in legacy outer version 1 or 2 returns `legacy_unchanged`
  without defaulting or upgrading it. A present extension in version 1,
  unsupported outer/schema version, stale, oversized, corrupt or invalid
  byte payload returns a refusal with no replacement state/bytes. This
  does not add old world readers or imply that the current production
  loader accepts all v1 versions. A future caller must persist only
  through its proven atomic, nonoverwriting save path and never call
  `begin_new` automatically after refusal. This module has no FileAccess.

## Reproduce

Pinned official Godot 4.6.3, no Main/startup/renderer/OS state required.
Use a brand-new synthetic HOME and XDG_DATA_HOME. The ordinary fixture
does not write files. Optional separate process writer/reader only use
`user://lr068-codec-qa-only.dat`; the test writer refuses to replace any
existing fixture. Cold reader cross-checks exact regenerated canonical
bytes and leaves the original file unchanged.

~~~sh
godot --headless --audio-driver Dummy --single-threaded-scene --path . \
  --script res://qa/lr068_household_checkpoint_codec_test.gd
godot --headless --audio-driver Dummy --single-threaded-scene --path . \
  --script res://qa/lr068_household_checkpoint_codec_test.gd -- --write-fixture
godot --headless --audio-driver Dummy --single-threaded-scene --path . \
  --script res://qa/lr068_household_checkpoint_codec_test.gd -- --read-fixture
~~~

Read the checked-in #71 roster, 40 households, 159 authored IDs, source
SHA-256 `5300955f10f1633bb2cea3ec9b99abe8e2cbcda4503ef74763f761ec2c6f8298`.
The test carries only a normalized fixture projection of reviewed
[#61 inventory](https://github.com/Khayom1/orom-game/blob/2618c9a357dc02066c126d130999efbb51bd38a7/assets/livestock/lr060_inventory.v1.json),
12 proposed households, 16 groups, 48 animal IDs, original source
SHA-256 `6c45c905d5a316d07ffca79238d1a94e5892510c03423bdff5e50ed4dd872921`.
Negative guards distinguish corrupted packet/schema/size/clock/checksum
from structural receipt, count, actor and cross-group failures. No
other head's raw data or code is copied in the codec itself.

API references: [Godot 4.6 JSON & parser limits](https://docs.godotengine.org/en/4.6/classes/class_json.html),
[HashingContext](https://docs.godotengine.org/en/4.6/classes/class_hashingcontext.html),
and [PackedByteArray](https://docs.godotengine.org/en/4.6/classes/class_packedbytearray.html).
No save/world/LAN integration, public release, Android result, or
actual household-story completion is implied.
