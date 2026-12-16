# LR-124 · Detached civic public-display verification

An independent executable **verification witness**, not a live display
component, source adapter, service portal or new UI demo. It checks the
redacted export's exact schema, Tajik inert text and static document
semantics; it projects no identities, grants, actions or actual service
claims. The existing J4 civic UI and J2 civic logic are unchanged.

## Frozen source and scope

Task `LR-118/124-J4-CIVIC-DISPLAY`, detached prefixes only, under the J2
offer observed in `LIVE_REQUESTS.md` blob
`e6466ca5759d4df4103eef9d078271d439eec5aa`. The sealed source is
[83056ee4](https://github.com/Khayom1/orom-game/commit/83056ee4a986913a5e0040571a97a573d0fa5bbe),
tree `a0e18444445f70da78c0693e6f4cead30488436a`.
The [author replay](https://github.com/Khayom1/orom-game/blob/83056ee4a986913a5e0040571a97a573d0fa5bbe/docs/evidence/lr118-civic-redaction-v11-review/author/source-replay.json)
blob `e74df1cac1b68127eb9499c31a6fcc37f9a7cbf9` and
[independent receipt](https://github.com/Khayom1/orom-game/blob/83056ee4a986913a5e0040571a97a573d0fa5bbe/docs/evidence/lr118-civic-redaction-v11-review/peer/independent-replay.json)
blob `ae65fb17c41037aa55173d384f3001228edc0c55` describe the exact removal
of `fixture_scope.name` from the public record. The upstream author
replay SHA-256 matched the independent receipt. Only two already-redacted
records are extracted here, field-for-field: valid reference and invalid
late bookend. No previous caller-label vectors, upstream source code, real
person data, profiles or saves are copied or used. The upstream counts of
28 vectors / 144 checks are recorded as producer-review context, not
included in this package's test count.

## What the witness checks

- Exact field sets and types, known public source identities and per-kind
  axes. All 16 effect/authority flags must be the JSON boolean **false**.
  Unexpected fields, numbers-as-booleans, changed pins, duplicate
  rows and mixed stages give a blank localized hold, not partial labels.
  Scope numbers, machine site IDs and producer pins are checked but not
  reflected back in the display.
- Clinic closure is explicitly **not supplied**. “Reference ready” is
  informational text, not “open.” School, clinic and help desk labels do
  not create attendance, medical, route, dispatch, payment or staff
  controls. Empty, pending, held, invalid and cancelled projections have
  no rows and keep a Tajik status visible.
- A local one-shot presentation ticket invalidates old callbacks; a
  later terminal hold or any changed accepted public state blanks all
  sibling rows. Cancelled and superseded tickets cannot update or erase a
  newer projection. This serial test boundary does not reconstruct
  upstream object identity, authenticate a producer, prove live freshness,
  or admit any stock integration. Equal `frame` and `minute` do not
  attest simultaneous real observations.
- The inert HTML witness checks language, heading order, explicit status
  semantics, list structure and absence of controls, scripts, links,
  destinations, or free-form field reflection. The fixed text/background
  pair has 12.974:1 **calculated** contrast. No browser rendering,
  screen-reader speech, live announcements, real accessibility tree,
  graphical acceptance, or physical device was tested.

## Reproduce

From the repository root on Linux with Python 3.10+:

    slug=lr124-civic-display-verification
    PYTHONDONTWRITEBYTECODE=1 python3 "tests/jarvis4/$slug/test_public_display.py" -v
    PYTHONDONTWRITEBYTECODE=1 python3 "prototypes/jarvis4/$slug/public_display.py" --case late-hold
    PYTHONDONTWRITEBYTECODE=1 python3 "prototypes/jarvis4/$slug/public_display.py" --case reference --html
    sha256sum -c "docs/evidence/jarvis4/$slug/SHA256SUMS"

The CLI uses only the pinned local sanitized fixture (no external record or
filename argument). It emits JSON or a non-interactive HTML document on
stdout. **17 tests passed** on Python 3.12.16, normal and optimized,
including all 16 individual flag substitution/omission cases, caller
field injection, equal-common-axis state substitution, atomic late holds,
local cancellation/replay, closure semantics and static markup checks.
See `display-verification-receipt.txt` for exact sample output digests.
No live data, moderation/service actions, Godot, stock UI, seat,
engine, APK, CI, device or release was used.
