# LR-121 B · Native mock route registry

This isolated readiness fixture contains an empty route mount, not another
phone shell. The allowlist follows the exact native phone shell
`c2d0dc3aa2ea2af69f03277b25e4decfc1ebf4bd`. Published map
`6fa896de8797a754b3e8c8eb75e74f5d0a6c947d`, capture
`08357c1cf4db2c839254a4bbea3fb62b4984e011`, communications
`6efd72e2cc635c963bdad69cef3404a2a0c09b2c`, and widgets
`f6ff3d266596b935e569790158914656725baa54` informed the local boundaries.
No code, scene or service from those packages is loaded here.

## Contract

1. Host code can register one trusted, local zero-argument mock factory for
   each allowlisted app. It returns a typed `MockScreen` with a new unparented
   `Control` and optionally a focus target within that view. Registered keys
   do not activate any app; omitted or invalid factories do not swap a view.
2. A committed mount returns the exact `Lease` object for its route and
   monotonic generation. A callback must present that object and a live,
   visible sender in the active screen subtree. A matching string,
   generation number, or forged/copied object cannot grant ownership.
   This is local lifecycle discipline, not authentication or sandboxing of
   trusted GDScript callables.
3. A candidate is provisional through attach, native ready and initial focus.
   If it hides (even transiently) or leaves the tree during settlement, the
   registry discards it and restores the still-valid previous focus and route.
   No lease is granted and no generation is consumed.
   A successful replacement revokes the prior lease, hides the old view
   and queues it for deletion. Same-route replacement is also a new
   generation. A rejected factory or failed mount keeps the active route
   and restores the previously focused Control when it is still valid.
   Factory and focus-entered signals cannot reenter an in-progress switch.
4. Explicit close may return focus to a weak, external launcher in the same
   viewport, only while it remains valid and focusable. Hide (including
   ancestor hide) and detachment of the registry or the active view's own
   root revoke that exact lease without forcing focus. An active observer
   is bound only after a visible mount settles, and revokes on the native
   visibility event even if an earlier callback has already re-shown the root.
   Showing/reattaching alone never revives a revoked lease.

The fixture creates simple native mock labels and buttons only in its tests.
It does not implement stock routing, phone apps, real permissions, network,
device services, game data or persistence.

## Verification

```sh
python3 tests/jarvis4/lr121-b-route-registry/run_headless.py --engine godot --expect-version 4.8.stable.official.6b1d9928d
sha256sum -c docs/evidence/jarvis4/lr121-b-route-registry/SHA256SUMS
```

The launcher imports and boots a disposable copy with isolated XDG paths and
runs the native GDScript fixture. Preinstalled **Godot
4.8.stable.official.6b1d9928d** passed **59 assertions** covering failed and
same-key replacement, stale/cross-host ownership, native signal/focus,
reentrant focus rollback, and hide/detach/reattach. A disposable mutation
removing exact lease identity was rejected in the original package.

Lifecycle follow-on from exact published `266c1f7f87ea1a82e9e861ff927b9c1e2b8d598e`:
the 51-check suite failed 9 assertions using that original registry, including
active root hide/show and remove/readd lease revival, and prior-route/focus
loss when a provisional candidate hid itself during native focus. The first fix
passed all 51 with no engine errors. The added controls also cover
transient hide-then-show, recovery without generation loss, and rejection
of late signals from a previously revoked root.

Startup listener-order follow-on from published
`354a8be76a37605b1cea5abc70a953c21bd38bb9`: the candidate's earlier native
visibility listener can observe its own hide and re-show it before the
registry observer sees the final visibility. Exact parent failed three
assertions with the new witness. After first confirmed visible attach,
the current provisional focus phase latches any visibility signal, so
that case does not publish a lease or consume a generation. The
startup-only code passed all 54 checks at that point.

Committed-root follow-on: a separate probe found the same observer
ordering after commitment. With the complete 59-check suite, the
startup-only correction still failed that active-root check. Once the
active observer revokes the exact lease on the event, all 59 pass. The
additional witness also proves that a no-op show and ordinary healthy
route replacement do not falsely revoke a committed route. The check
does not certify arbitrary factory side effects or promise to roll them
back.

**Not verified:** Godot 4.6.3, actual rendered controls, touch, target
hardware, assistive technology, or any real OROM integration. No downloads
or runs of another binary were used for this fixture.
