# LR-121 C · Native workshop and civic service preview

An isolated Tajik Godot Control scene, staged independently of the OROM game.
This is the first bounded C slice: workshop condition and diagnosis, parts
and timed quote presentation, a candidate-only result, civic availability,
and loading/error recovery. It does not begin or complete a service. It
does not implement workshop economics, parts inventory, towing, vehicle entry
or doors, dashboard controls, routes, school/clinic operation, gameplay,
condition changes, persistence or save compatibility. Those remain
separate engineering and integration work.

## Try it

From the repository root using a local Godot binary:

    slug=lr121-c-native-service-ux
    runtime="$(mktemp -d)"
    export XDG_DATA_HOME="$runtime" XDG_CONFIG_HOME="$runtime" XDG_CACHE_HOME="$runtime"
    godot --path "tools/jarvis4/$slug"

Only the isolated sample project is opened. On Linux the suggested temporary
XDG location keeps Godot's directory initialization outside both the game
and checkout. The prototype scripts do not read/write user files; generic
and desktop engine file log settings are disabled for this project.

- Select the available workshop, open the read-only inspection, manually
  advance through the synthetic loading step, review the service and
  confirm the **candidate**. The example estimate is 84 game minutes;
  two brake-pad sets, one brake-fluid unit and one engine-oil unit are
  displayed as requirements, not reserved or consumed. `fee_minor_units:
  null` denotes no connected economy, **not free**.
- In a quote, advance the fictional clock three times (five minutes
  each); starting exactly at the cutoff is too late. Explicit refresh
  of the same displayed proposal is possible only before the synthetic
  source deadline. The preview does not wait or compute repairs.
- Closed/unstaffed/unknown workshops keep current diagnosis visible, but
  block the quote. Unknown parts and stale diagnosis also block it.
  Bakery, shop, clinic and school choices show **fictional** schedule or
  staff states. The school retry may reload the fictional details, but
  does not turn an unknown service into an active one. Canceling that
  retry preserves the original lookup failure.

## References and contract boundary

LR-121 C brief: owner intake verified in `LIVE_REQUESTS.md`, observed blob
`1ab48711d973cef776fe35777722405a4612895a`. Stock read-only base #90:
`b4b69a392ca76e466fcdce5cdce02d6bed38a5a1`. This reuses the aligned LR-119
workshop UI semantics without copying it or changing its existing paths.

The fixed workshop numbers come from the pinned offline
[J3 workshop fixture receipt](https://github.com/Khayom1/orom-game/blob/f66511f0df7e6617e4b2ff59b06ca69c30667ddb/docs/evidence/jarvis3/j3-119-vehicle-workshop/fixture_receipt.json),
blob `47c7c99d249ab4ea1f6186d11802b6767c966fd0`. The golden quote starts
at minute 900 and is not actionable at 915. The fixture evidence reports
candidate revision 17→18 and unchanged fuel (28,703 mL); these are display
constants, never applied by the Control. Any **real completion** would
require an authoritative host save, which this package does not have.

J2 civic schedule and staff authority and J3 vehicle/workshop authority
remain separate, unconnected producers. Fixture names are not proof that
any live location offers a service. No adapter, new adopted contract,
installation, shared dependency or runtime game integration is implied.

## Reproduction and limits

In the same isolated XDG environment:

    godot --version
    godot --headless --path "tools/jarvis4/$slug" --quit-after 2
    godot --headless --path "tools/jarvis4/$slug" --script "$PWD/tests/jarvis4/$slug/test_native.gd"
    sha256sum -c "docs/evidence/jarvis4/$slug/SHA256SUMS"

The checked binary was **Godot 4.8.stable.official.6b1d9928d**. The
launch and test driver loaded actual native nodes, drove their signals,
checked 48-logical-pixel control minima and Tajik character support in the
theme font, and replayed the accepted and rejected display states. See
`native-headless-receipt.txt`. These are headless scene and model tests;
the 4.6 compatibility target is not a 4.6.3 engine test. No rendered
graphics, assistive technology, touchscreen, Galaxy A35, frame timing,
native stock game, delivery build, APK, PR or CI was tested.
