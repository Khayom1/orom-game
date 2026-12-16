# J4-013 standalone phone interaction prototype

Home, mock notifications, two original inline gallery illustrations, and a
preview-only volume setting. Fixtures are invented; no network, audio, profile,
device notifications, real gallery, persistence or game wiring. Source
orientation only: baseline `b4b69a392ca76e466fcdce5cdce02d6bed38a5a1`,
`game/phone_ui.gd` and `game/phone_store.gd` read-only.

## Volume control labelling follow-on

Relative to standalone commit `8334f547a1fdbc846b79d086f1101e7a79c58bb4`,
an explicit fixed Tajik label references the native 0–100 slider by ID.
Its changing percentage is a separate, visible `output` linked to the slider.
The output is hidden from assistive technology because it duplicates the
range's native value. It is not part of the accessible name or an extra live
announcement. While the slider moves, the page updates the value without
recreating the control. The phone state module and transient state are unchanged.

Serve `tools/jarvis4/j4-013-phone-interactions` locally. Run
`node --test tests/jarvis4/j4-013-phone-interactions/test_phone.mjs`. The three
original state tests and two new entry tests passed on Node 24.24.0.
The entry tests execute the exact inline page module with a synthetic DOM, not a
browser. They verify label association and stability, the sibling percentage,
both bounds, transient reopen/reset and rejection of malformed injected
numeric input. Native browsers may normalize invalid slider values before
dispatching any input event. Browser layout, keyboard and real assistive
technology/device acceptance were not run; this check does not certify them.
