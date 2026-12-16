# LR-119 · Proposed workshop UI contract (JARVIS 4 companion)

An isolated, Tajik-language preview of how inspection and proposed workshop
service could be shown. Nothing is connected to a game, device, NPC, real
vehicle or workshop, inventory, economy, reservation, or save. No purchase,
service request, wait, parts reservation/consumption or repair takes place.
Confirmation shows a display-only candidate, not a completed service. Only
an authoritative host save could establish a real completion. Reload resets
the preview.

## Try it

From the repository root:

    python3 -m http.server 8119 --bind 127.0.0.1 --directory tools/jarvis4/lr119-workshop-ui-contract
    # Open http://127.0.0.1:8119 in a local browser.

- Choose the available fixture, view the inspection, review either service,
  then explicitly confirm or go back. A service card shows a parts state and
  estimated fictional game minutes, not real time or a progress countdown.
  No price is calculated or displayed.
- Other fixtures show closure, no staff, unknown staff, unavailable or unknown
  parts, all options blocked, stale/missing/failed inspection, and inspection
  for another vehicle. A current matching read-only diagnosis and part state
  remain visible while the workshop is closed or unstaffed. Quotes do not
  appear in those states. Nothing silently picks an alternative.
- While reviewing a quote, advance the fictional clock five times
  (three minutes each). Reaching the start cutoff is too late. An explicit
  refresh can quote the same option only if both input records still allow it.
  A new input state requires explicit replacement via the fixture or validator.
- The JSON panel lets you validate an edited fictional proposal. Edits do not
  take effect until validated. Rejected input gives a closed state, not a
  fallback quote. The panel takes no file uploads and does not transport text.

## Boundary and proposed input

Direct owner LR-119: [7c1dc026](https://github.com/Khayom1/orom-game/commit/7c1dc026198ad4fff0413b1822cdebeac1cec793),
ledger blob `f27679c31108d65dbfaedb50f69882cf06d7c30c`. V2 acknowledgment:
[01cdf188](https://github.com/Khayom1/orom-game/commit/01cdf1880f4236f65e9ecddbffe41053077dff16).
Baseline #90 is `b4b69a392ca76e466fcdce5cdce02d6bed38a5a1`.
Read-only stock orientation: `game/rural_layout.gd:30` names a workshop site;
`game/rural_life.gd:449–456` distinguishes scheduled hours from staff presence.
Neither establishes a working LR-119 repair loop. The visual art and J4
preview code are original; the shared example is a presentation extract
from the following pinned J3 evidence.

### Shared J3 brake and oil fixture

Source: [J3 workshop README](https://github.com/Khayom1/orom-game/blob/f66511f0df7e6617e4b2ff59b06ca69c30667ddb/docs/evidence/jarvis3/j3-119-vehicle-workshop/README.md)
and [fixture receipt](https://github.com/Khayom1/orom-game/blob/f66511f0df7e6617e4b2ff59b06ca69c30667ddb/docs/evidence/jarvis3/j3-119-vehicle-workshop/fixture_receipt.json)
(blobs `f6577a5fb522cbaaa213bff02a47919ee1ba463c` and
`47c7c99d249ab4ea1f6186d11802b6767c966fd0`). The UI mirrors the receipt's
84 game minutes, two brake-pad sets, one brake-fluid unit and one engine-oil
unit. At fictional minute 900, the quote expires for start at minute 915
exclusive. The J3 candidate advances workshop revision 17 to 18 and leaves
fuel unchanged at 28,703 mL. These are fixed evidence values, not results
computed or applied by J4. The J4 sample labels/IDs are fixture aliases,
and the quote and candidate screen do not run or connect to the J3 module.

Version: `orom.j4.workshop-preview.v1`. See a full sample in
`contract.js:rawFixture` or in the JSON panel. The envelope has
`fictional: true`, a synthetic minute 0–1440, a workshop/vehicle scope with
`demo-…` IDs, and two optional records:

| Proposed input | Contents | Gate |
| --- | --- | --- |
| J2 availability | Workshop ID, snapshot ID, validity window; schedule open/closed/unknown; staff present/absent/unknown. | Quotes need both open and present on a current matching snapshot. Unknown or missing is not authority, but does not black out diagnosis. |
| J3 inspection | Workshop and vehicle IDs, snapshot ID, validity window, completed/failed outcome, bounded findings and options. | Matching current completed inspection can be read independently. Failed, stale or wrong identity cannot produce a quote. |
| Option within inspection | Unique synthetic ID, predefined scope-matched service, parts state, estimate (1–180 fictional minutes). | Available or not required. Missing and unknown parts never authorize a quote. |

These are **proposals**, not adopted J2/J3 API schemas or a handoff of their
work. Provenance labels do not authenticate the producer. The preview uses
`issuedAt <= minute < expiresAt`. A reviewed quote binds both synthetic
snapshot IDs and the exact selected option; its cutoff is the earlier of
both input expiries and a 15-minute sample window, exclusive. Quotes do
not reserve parts. Confirmation is gated again at the preview transition.
`fee_minor_units: null` means the economy is not connected, **not free**.
No price fields, arbitrary labels, repair formulas, post-repair condition,
persistence, action receipts from input, or external adapters are accepted.
Input uses browser `JSON.parse`: duplicate names take the last value
before field validation; duplicate names are not independently rejected.
The standalone JS reducer can be called with fabricated in-memory state
by code that invokes it directly. The visible UI constructs state via the
sample/validated-input flow. Neither mechanism is authorization, a
signature, or a production security boundary.

## Verification

    node --check tools/jarvis4/lr119-workshop-ui-contract/contract.js
    node --check tools/jarvis4/lr119-workshop-ui-contract/preview.js
    node --test tests/jarvis4/lr119-workshop-ui-contract/test_workshop.cjs
    sha256sum -c docs/evidence/jarvis4/lr119-workshop-ui-contract/SHA256SUMS

Node 24.24.0: ten tests passed. The bounded replay checked 433 reachable
states, including visible diagnosis with blocked service, blocked parts,
wrong-scope input, exclusive quote expiry and explicit refresh, invalid JSON,
the pinned brake-and-oil evidence, inert candidate and detached control
rejection. The entry-point test reads the actual HTML and runs both declared
scripts with a minimal simulated DOM.
Loopback HTTP returned the exact HTML and both scripts with expected MIME.
These are not rendered-browser, screen-reader, Godot, physical-device,
integration, native economy or performance results. No APK, CI or release
is needed to run this isolated package.
