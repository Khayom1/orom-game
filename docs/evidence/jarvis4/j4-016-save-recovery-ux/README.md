# J4-016 · Save, Continue and recovery experience

A standalone Tajik-language UX fixture, not a game menu or an actual recovery utility.
All checkpoints, error conditions and state changes are simulated in memory. There is
no upload, download, browser storage, game API, real user data, or live network operation.
Reloading discards the preview state. The illustrated landscape and code are original
work for OROM. No external assets, fonts, libraries or services are required.

## Run and inspect

From the repository root:

    python3 -m http.server 8046 --bind 127.0.0.1 --directory tools/jarvis4/j4-016-save-recovery-ux
    # Open http://127.0.0.1:8046/ in a local browser.

The fixture selector controls the current scenario. "Қадами навбатӣ" advances synthetic
loading (two steps) or saving (one step); it does not measure elapsed time. "Такрори санҷиш" starts
the selected demo over; “Аз аввал” returns to the clean fixture, never overwriting data.
The status line announces changes, action transitions refocus the heading, and native
buttons and a labelled select support standard keyboard interaction. No timeouts advance
automatically, so there is time to read each state.

| Fixture | Primary path | Guard or recovery |
| --- | --- | --- |
| ready | Continue → load → play → Save → confirm → saved | Cancel during loading, Save confirmation or saving |
| empty | New → play → Save → menu | No Continue offered until simulated save succeeds |
| backup | Inspect older backup → open explicitly → play | No silent fallback; cancellation preserves the menu |
| unsupported | Version mismatch | No overwrite, Continue or fallback action |
| interrupted | Incomplete checkpoint | No new save or discarded data |
| damaged | Both copies unusable | No invalid restore path |
| timeout | Safe-position loading stalls | Menu or explicit retry; no save during failure |
| writeError | Confirmed Save fails | Prior state retained; Back or explicit retry |
| guest | Guest view only | No local write or actual network activity |

Completing an explicit retry in the timeout and writeError fixtures clears the simulated
fault. Canceling any stage of that retry preserves the fault and the prior checkpoint.
This is not a prediction about recovery in the game. The prototype adds its own
confirmation screens; they are not a claim that stock OROM implements those screens.

## Verification and boundaries

    node --check tools/jarvis4/j4-016-save-recovery-ux/recovery.js
    node --test tests/jarvis4/j4-016-save-recovery-ux/test_recovery.cjs
    sha256sum -c docs/evidence/jarvis4/j4-016-save-recovery-ux/SHA256SUMS

Node 24.24.0: nine tests pass, including traversal of 78 distinct reachable fixture
states, cancellation of pending loading and saving retries, accurate progress totals,
invalid-event rejection, stale repeated clicks, and the real HTML script entry
with a small simulated DOM. The entry test is a wiring test, not a browser rendering
or assistive-technology result. No real saved game, native runtime, LAN, APK, Android
device, or physical touchscreen was accessed or tested. No CI or release is needed.

Read-only orientation: OROM baseline b4b69a392ca76e466fcdce5cdce02d6bed38a5a1,
game/world_save.gd lines 30–73 and 242–335. These regions cover checkpoint validity,
backup eligibility, restore timeout, preservation and write guards. The preview does
not decode that file format or validate actual saves. Its policies simulate only the
listed scenarios; they must not replace runtime safeguards or be integrated automatically.
