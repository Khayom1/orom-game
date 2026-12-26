# Code38: observed household taxi boarding

The earlier rank test stopped either at an empty repositioning departure or
after 4,900 physics frames. Neither is a valid success/failure criterion for
an actual scheduled passenger. In the day-zero replay the market shopper
`p017_n01` (Mohira, household 133) was already walking in a real collision
body, eight metres from the rank when the bounded test ended. The workers
had already boarded reconstructed journeys at the normal new-game start.

The longer stationary baseline then found a genuine service defect: the
passenger reached the bay but was still waiting at game minute 913 even
though the neighbouring bay had working cabs. The fixed-bay assignment kept
this person from using an available cab.

The controller now offers an actual seated-capacity slot in the adjacent
Yozgand bay after 12 game minutes of waiting, only when the source bay lacks
a usable cab and the NPC has a streamed collision body. The resident walks
the short same-kerb link, retains their identity and destination, and the
receiving taxi may hold for at most 16 game minutes for that transfer. No
road crossing, forced boarding, or collision exception is introduced.

The revised test opens the shipped title and Solo world, uses the existing
household calendar, requires that exact NPC to walk with a native collision
body to the actual kerb, and checks the original resident's seated model
travelling in the same cab for more than nine metres. Empty dispatches
cannot satisfy the new assertion. No resident, taxi, seat or trip is
injected; no collision rule is relaxed.

Two modes share the same native approach, boarding and departure assertions:

- Default: advances the existing off-screen timetable to the approach
  envelope, then resumes the production physics loop with the observer at
  the rank. The preliminary native replay observed 57.417 m walked,
  a 0.05705 m maximum sampled step, a real seat and one actual boarding.
- `TAXI_WATCH_FULL_DAY=1`: keeps the observer at the rank from the normal
  new-game start until the same resident's boarding and departure. This
  allows up to 9,000 physics frames instead of the earlier premature cutoff.
  After the adjacent-bay fix: **13/13 passed**, one actual boarding,
  65.737 m of collision-body walking (including the adjacent queue),
  peak sampled step 0.05706 m, and same taxi drove beyond nine metres at
  game minute 746. Before the fix: 11/13, no target boarding by minute 923.

Additional regression results on the fixed controller: 80/80 household
calendar/seat/lease checks and 14/14 intertown service checks, including
4,458 Panj path samples with no unsupported ground or static contact. The
full observed test is the direct evidence for this defect; it does not
certify all possible combinations of traffic and rank obstructions.

Run with an isolated save directory:

```sh
XDG_DATA_HOME="$(mktemp -d)" TAXI_WATCH_FULL_DAY=1 \
  godot --headless --fixed-fps 60 --path . \
  --script qa/world_traffic/school_market_taxi.gd
```

The replay uses 3x simulation time after the initial frames. It verifies
world-state/body continuity, walking, seat assignment and movement in the
native engine, not frame rate, battery, graphics on Android, or the complete
passenger door-opening/entering animation. Desktop WebRTC is not installed in
the test environment; this is a Solo test only.
