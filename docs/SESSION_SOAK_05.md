# A complete normal offline day

The separate `offline-session-soak` Actions job observes the actual production
main scene for **1440 real foreground seconds**, one complete active game day.
It uses the pinned official Godot 4.6.3 Linux executable, default Balanced/30 FPS
cap and a new isolated XDG data/config/cache directory. It does not select
inspection, smoke-test or Android-test mode, change time scale or quality,
move actors, inject input, force weather or force an autosave.

This is **headless functional and resource-lifetime coverage**. It does not
measure rendered or physical Galaxy A35 FPS, heat, battery use, listening
quality, native microphone quality, or world traversal across all districts.
The real soundscape still runs through the Dummy audio mixer. Distant rural
residents retain the production logical/physical LOD policy.

## Required evidence

`tools/run_session_soak.py --godot godot --source-commit "$(git rev-parse HEAD)"`
runs `qa/session_soak.gd` without an acceleration or short-duration option.
The outer process has a 1590-second deadline. CI gives this independent job
45 minutes including the licensed asset preparation/import/bake stages;
Android build/export/playtest assertions remain separate and unchanged.

Every minute, the native observer flushes a full record to
`build/soak/observations.jsonl` and emits a small progress line to the Actions
log. It reads actual climate, clock, normal autosaves and their checksums,
six beach guests, six household residents, twelve rural identities, four
fauna records, node/resource/physics/memory counters, terrain/decor bounds,
and the production planner's published concurrency/query limits.
`rural_life.diagnostics()` is deliberately not called because that function
synchronizes records; the observer reads its records directly.

Only first/last snapshots and bounded aggregates remain in the native
observer's memory. All 25 full snapshots are streamed to disk. Recorded memory
ranges and changes are observations, with no invented RAM/FPS threshold that
could turn a problem into a passing result. Minute-sampled displacement is
explicitly a lower bound, not reconstructed distance walked.

The Python observer records Linux RSS/high-water/thread metrics and checks
the game's own descriptor-to-inode mapping against TCP/TCP6/UDP/UDP6 tables
every five seconds. An unrequested owned IP socket fails the run. These are
sampled absence observations, not a packet-capture claim that a transient
socket could never have existed. The evidence must cover the full day with one
stable PID and finite increasing monotonic timestamps. A gap above 15 seconds
(three nominal periods, allowing host scheduling jitter), or a missing first
or final coverage window, rejects the run. The heartbeat file has its own
SHA-256 in the final receipt; one isolated empty-socket sample cannot pass.
The native observer also verifies LAN/call
state and that microphone intent, permission requests, player and capture remain
absent. Godot 4.6 exposes an input activation setter without a corresponding
global active-state getter; the observer does not claim that unavailable query.

Acceptance requires all 1440 seconds, every minute 0 through 24, a real
one-day clock advance within 0.5 seconds of the measured foreground interval,
normal checksum-valid autosaves, unchanged source/assets/official executable,
clean native exit, retired ambient playbacks, no orphan/planner leak and no
unexpected engine error. A marker printed before a teardown error cannot pass.

The `orom-offline-soak` artifact contains:

- `source-proof.json`: exact commit, official engine hash, harness hashes,
  before/after identity, process result, error list and evidence hashes.
- `source-before.json` / `source-after.json`: every tracked Git blob and its
  local SHA-256, plus all prepared assets used by this checkout.
- `session-soak.json`: native final assertions, first/last state and bounded
  aggregates. Its absence means the run did not finish.
- `observations.jsonl`, `process-heartbeats.jsonl`, `engine.log`: flushed raw
  observations, OS metrics and full verbose native output.
- `userdata/`: the normal offline save files from this isolated test account.
- Import/bake logs and `SOURCE_COMMIT` alongside the observer directory.

## Previous interrupted observation

The earlier local source-15 attempt at
`5ca979591d8760753b10b6f8de190d0eee429306` reached the independently observed
20-minute checkpoint: 1200.003 real seconds, 26 normal checksum-valid saves,
no observed invariant failure, and actual weather/night resident activity.
The executor was replaced before a terminal receipt or after-hash audit
could be recovered. That attempt is **incomplete and unaccepted**; it is not
a 24-minute pass or evidence of a game crash. The durable CI job replaces
that missing coverage rather than relabelling the partial observation.

Before publishing this harness, a deliberately interrupted 70-second prefix
was executed against the uncommitted source-16 candidate. It observed normal
shipping flags, default 30 FPS cap, time scale 1, enabled soundscape and normal
guest/household/world saving. The first full minute measured 60.005863 real
seconds and 59.971397 clock seconds; the normal 23,986-byte world save passed
its checksum. No invariant/runtime error occurred, LAN counters stayed zero,
and source/official engine hashes remained unchanged. This validates the
observer's real field access and first autosave only; its intentional external
termination is neither full-day acceptance nor a game crash. The complete
1440-second source-bound CI report is still required.

## CI15 scene teardown finding

Source 15's main build failed after `OROM_PRODUCT_HERD_CAPTURE_OK`: ObjectDB
leak warning and six resources still in use at engine exit. Export and Android
did not run. The source's capture closed its tree after one idle frame despite
starting real ambient Vorbis playbacks. In the same run, the retained village
world gate measured 109 ms before four stopped playbacks retired. The capture
now calls the existing soundscape shutdown contract and checks retirement
between frames until a 1000 ms deadline, with a required assertion and correct
movie frame count. That deadline is soft: a single blocking native render frame
cannot be preempted by GDScript and can exceed it. The outer render process
timeout remains the wall-clock bound. A fresh local fixed-path attempt retired
its actual ambient playbacks and exited without the former resource leak, but
failed the separate unchanged 35-second terrain/fauna readiness assertion;
that attempt is retained as failed, not as full herd acceptance.
Herd capture also runs verbose so any remaining leaked identities are visible.
This is a bounded source-backed correction; acceptance still requires its
actual next native render and clean teardown.
