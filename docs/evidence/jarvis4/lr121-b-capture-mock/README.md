# LR-121 B · Standalone mock capture and gallery

This is an independent, native Godot fixture following the LR-121 B phone
shell (`c2d0dc3aa2ea2af69f03277b25e4decfc1ebf4bd`) and original J4-013
interaction intent. It does not alter or mount either phone project or the
game. It shows Tajik fixture selection, request, cancel, mock outcome, empty
and full gallery states, and explicitly labelled removal.

## Contract

- An instance creates a process-local demo session tag. A real producer
  would need its own non-reused session identity; the demo tag is not an
  authentication credential. The model adds a bounded, monotonic request
  generation and a canonical request ID. Only one can be pending.
- A matching success must carry the same session, generation, ID, fixture,
  and exact nominal mock screenshot descriptor. The three descriptors are
  fixed metadata (320×180, 256×144, 160×90); no pixels, paths or media objects
  are produced or accepted. Known, matching demo failures settle pending
  without creating an entry.
- Late, canceled, cross-session, duplicate, or mismatched callbacks cannot
  create an entry or settle another request. Malformed/mismatched data
  leaves the valid pending request available for a correct callback.
- The gallery displays newest generation first. Its capacity is four;
  it requires explicit removal rather than silently evicting old entries.
  Removing an entry does not reuse its identifier, reset the clock,
  cancel a pending request or let a late callback restore the entry.
- All state is local to the running scene and callers get detached
  dictionaries. There is no camera/viewport capture, media data, permissions,
  file writes, save adapter, personal data, or network in the runtime code.

## Verify

```sh
python3 tests/jarvis4/lr121-b-capture-mock/run_headless.py --engine godot --expect-version 4.8.stable.official.6b1d9928d
sha256sum -c docs/evidence/jarvis4/lr121-b-capture-mock/SHA256SUMS
```

The launcher imports and boots a disposable copy with isolated XDG paths and
then runs its GDScript fixture. On the preinstalled **Godot
4.8.stable.official.6b1d9928d**, import, main scene and **891 assertions** passed.
The assertions include 480 reproducible seeded events, native signal/focus
checks, exact descriptor and error cases, and capacity/removal/duplicate
checks. A disposable mutation removing callback-to-pending identity matching
was caught by the stale/cross-session assertions.

**Not verified:** exact Godot 4.6.3, visual/device/assistive-technology,
actual camera/rendered screenshots, storage/permissions, or game integration.
No other engine was downloaded or invoked for this package.
