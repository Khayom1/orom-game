# LR-121 C · Standalone native vehicle dashboard

A read-only synthetic condition dashboard with five fixture choices. It does
not build on the workshop or civic-service package and does not bind to an
OROM vehicle or shared game scene.

- Read sample brake/body percentages and an integer speed. Values are
  illustrative metadata, not diagnostics or measured physics.
- See separate entry and exit eligibility. The mock rules require stationary
  state, the expected seating position and a clear entry/exit space. The
  preview buttons report the decision but never change seating or doors.
- See a local, unsent tow request and the fixture's independent authority
  on separate lines. A draft cannot grant authority. A mock approval
  cannot execute a tow or imply that a request was sent.
- The exact version-1 source tag and typed fields are enforced. The panel
  rejects missing, extra, mis-typed, invalid and non-synthetic data, clears
  stale indicators/drafts and disables actions until a valid fixture returns.
- Tajik controls use native widgets and accessible names. Feedback is
  configured as a polite native region. The project uses the documented
  enum value for [Godot 4.6 DisplayServer](https://docs.godotengine.org/en/4.6/classes/class_displayserver.html)
  and [Godot 4.8 AccessibilityServer](https://docs.godotengine.org/en/4.8/classes/class_accessibilityserver.html).

Run from the repository root with Python 3 and an installed Godot:

```sh
python3 tests/jarvis4/lr121-c-vehicle-dashboard/run_headless.py --engine godot --expect-version 4.8.stable.official.6b1d9928d
sha256sum -c docs/evidence/jarvis4/lr121-c-vehicle-dashboard/SHA256SUMS
```

The runner builds a disposable project and uses isolated XDG directories. It
performs editor import, boots the exact standalone main scene for four frames,
and runs the native GDScript fixture. **113 fixture checks passed** on
**Godot 4.8.stable.official.6b1d9928d**. These include real Control properties
and signal callbacks in headless mode, invalid/forged source rejection, both
policy outcomes, in-memory snapshot independence, and recovery after invalid
data. An intentional mutation which granted authority on drafting a request
failed both expected negative checks.

**Not run:** Godot 4.6.3, graphical rendering, device/touch or assistive
technology acceptance, or real vehicle, towing, simulation, network,
persistence and integrated game behavior. A future adapter requires a
separately authorized J2/J3 contract, trustworthy condition/clearance data,
a real authority boundary, and its own tests. None is wired here.
