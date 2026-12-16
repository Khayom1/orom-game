# LR-121 B · native phone communication fixture

Standalone, additive extension to J4-013's invented phone interactions. Label/state
orientation only: #90 `b4b69a392ca76e466fcdce5cdce02d6bed38a5a1`,
`game/phone_ui.gd` and `game/phone.gd` (read only). This is not the game phone,
a new navigation shell, a production adapter, or a claim of adoption.

## Try it

From the repository root with Godot on PATH:

```sh
sha256sum -c docs/evidence/jarvis4/lr121-b-phone-mock/SHA256SUMS
python3 tests/jarvis4/lr121-b-phone-mock/run_headless.py
```

The runner copies an allowlist into a disposable project with isolated home and
XDG paths. It launches the main scene and then runs the GDScript suite. No game
project, plugin, package download, account or device is needed. For interactive
inspection, copy the four files in `tools/jarvis4/lr121-b-phone-mock` to a fresh
directory and use `godot --path <copy>` with a display. Do not run the game root.

Choose Офтоб, send a preset, simulate a reply or choose an incoming/outgoing
call. Accept, decline, connect, cancel or end it. Advance a pending call with
three Интизорӣ steps to simulate a timeout. Back at contacts, simulate a message
from Моҳтоб, inspect its unread badge, then open that contact. Ситора is
unavailable. The empty-list and reset buttons change only this fixture.

## Boundary and evidence

- `mock_phone.gd`: detached snapshots, stable command errors and atomic rejection.
  Only three invented peer IDs and predefined message keys. No contact import,
  free text, real device identifiers, audio/microphone, network, file/save API
  or clock. Each thread and recent-call list holds at most eight entries.
  Calls bind the selected peer until idle; ticket IDs survive reset so delayed
  events cannot connect a newer call. Panel callbacks also bind a view revision.
- `mock_panel.tscn`: Tajik native controls with a simulation label, non-color
  status, focusable actions, 52-unit minimum button height and vertical scrolling.
- Verified locally on **Godot 4.8.stable.official.6b1d9928d** headless:
  main scene startup and **MOCK_PASS checks=276**. Checks include malformed
  commands, offline/empty recovery, unread isolation, timeouts, replay and
  history bounds; native pointer hit + click, Enter dispatch, button signals,
  focus, rendered text properties, font character presence and logical layouts
  at 320×568 and 412×820. The headless default window is not a mobile display;
  tests explicitly set viewport scaling and assert the hit target.
- Not tested on target 4.6.3, visually on a display, with assistive technology,
  real touch, Android/A35, or in an integrated build. No APK or CI action.
