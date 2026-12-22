# Host foreground gate: CI inputs and bounded retirement

This is a runner-only successor to `1344cb5244e61829450987b931d4b7dcb820b099`.
It does not change `game/product_world.gd`, the native peer fixture, the original
550ms watchdog, any native assertion, or the prepared source16/a49 courtesy
replays. Actual BEFORE/candidate LAN execution is still **unrun**. No engine,
editor, import, APK export, or CI job was started for this checkpoint.

## Two explicit input modes

`tools/test_lan_host_focus.py` retains `--prepared-receipt` for the independent
read-only donor consumers. The complete donor-validation function and native
report validator are unchanged from1344, including their refusal conditions.
The two modes are mutually exclusive; an absent mode cannot silently fall back.

The new `--prepared-local` mode is only for the same, resolved Actions checkout
that contains the committed runner, checker and fixture. It requires the exact
selected source, `GITHUB_ACTIONS=true`, repository `Khayom1/orom-game`, matching
workspace, explicit `OROM_CHECKOUT_SOURCE`, and positive run/attempt identifiers.
The PR head SHA is used; GitHub's synthetic PR merge SHA is not substituted.
These are recorded execution claims. Final delivery must also match the actual
provider run/attempt and original artifact ZIP; environment variables alone are
not presented as provider authentication.

`tools/host_focus_inputs.py` performs file inspection without importing or
regenerating assets. Before and after the native peers it checks:

- The complete bounded assets/import inventory, private ordinary files and
  every path component. Symlinks, dangling links and hardlinks are refused.
- Original raw hashes, exact import remaps, ordered destination MD5s, bounded
  GST2/RSRC/RSCC headers and external resource/UID dependencies.
- The generated build's selected source/version, pinned4.6.3 import and
  reimport logs, mesh-bake completion, and the complete texture-cache receipt.
- Exact source/controller/fixture Git bytes and modes, and the official engine
  SHA256 `f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3`.

The resource-table parser preserves the bounded implementation reviewed in
render-budget checkpoint `720b80d22efd812ba5264b9645bf05ece36df421`.
It is not a texture decoder or a visual, acoustic or physical-device test.
The before/after input maps are generated observations, not Git blobs.

## Termination and partial evidence

The original deadlines remain:90s per native peer,105s runner wait after both
launches,120s external timeout, and5s external kill grace. No fixed FPS,
time-scale override or simulation change is added. Both owned process groups
receive TERM before a single shared2.5s wait. Remaining groups receive KILL,
followed by a shared1s reap wait. Acceptance requires both leaders reaped,
both groups gone, no cleanup errors, clean zero exits and the original complete
native reports and raw assertions.

Process registration temporarily defers the Python signal handler, without
blocking the operating-system signal mask. The owned PID and atomic launch
receipt are registered before a pending signal is redelivered. This preserves
cleanup ownership if interruption arrives inside `Popen`, or if writing the
launch receipt fails. Blocking the parent's mask during `Popen` was tested and
rejected because the child inherited that mask and could not handle TERM.

An interrupted run is always failed. Cleanup happens before final evidence
writes. The partial receipt records owned commands/PIDs, return codes and
cleanup. It explicitly omits the expensive post-run input scan after outer
interruption so cleanup gets the original5s grace. A failed evidence write
cannot turn incomplete evidence into acceptance.

## Source-bound CI integration proposal

`LAN_HOST_FOCUS_CI_17_EVIDENCE/integration-proposal-3e4.patch` is an **unapplied**
proposal against integration source
`3e4bb53cf2a23beceea7b5f0f0bb834888ab9e9a`, not a modification of that branch.
Its receipt pins the original workflow/assembler blobs. The reconstructed
Python was syntax parsed only; it has not been exercised as a delivery gate.
Root owns shared integration and must review/apply it only after native
BEFORE/candidate acceptance.

The proposal adds one candidate-only invocation after existing rural LAN QA:

```sh
timeout --signal=TERM --kill-after=5 120 python tools/test_lan_host_focus.py \
  --godot "$(command -v godot)" --project "$PWD" \
  --commit "$(git rev-parse HEAD)" --prepared-local \
  --output "$PWD/build/host-focus" 2>&1 | tee build/host-focus.log
```

It uploads `build/host-focus` through the existing build-evidence artifact,
retains every existing gate, and introduces no additional APK, soak or trigger.
The wrapper has the literal `res://qa/lan_host_focus_peer.gd` required by the
workflow verifier. Because the runner's `proof.json` is not a flat assertion
report, the proposed assembler dispatch precedes generic `check_report()`.
It binds both peer files relative to that proof's own directory, not a global
search for another LAN fixture's `host.json`. It reuses the exact selected
source's pure `verify_peer()` for both original reports/logs, and checks source,
controller, input/pipeline, provider run/attempt, launch and retirement receipts.
The accepted provider-run JSON must contain its real `run_attempt`; the proposal
refuses a missing value rather than inventing one.

## Executed checks and limits

The first81-test checkpoint has **81/81 Python checks passed**, including the
original25 native-report receipt attacks. The final test process took5.816s
(6.229s including its outer receipt wrapper) on15December2026,
18:30:10.810970–18:30:17.040458UTC. Source hashes were unchanged and
`git diff --check` exited0. Raw log SHA256:
`618929f3556f995cd80047ee1a8c4121eebc943f1ba3a47592c9a6518905dd38`.

The earlier79-test run is preserved separately:78 passed and the real small
Python child reported inherited blocked TERM. Its log SHA256 is
`d04dbbf13741907a83eec72ddc8e158dfec4debc450ea5d0b76f229a55438831`.
It is an intermediate adapter failure, not a gameplay baseline result.

Tests cover wrong checkout/CI identity, forged build information, stale ordered
MD5s, missing imports, malformed headers/dependencies, UID mismatches, unsafe
links, incomplete cache receipts, source mutation, changed controller modes,
interruption before registration, failed receipt writes, resistant groups and
independent cleanup after one signal error. Subprocess fixtures execute only
small Python children. They are **not Godot, native LAN or Android evidence**.

Raw RED/GREEN logs and source receipts are kept beside this document. The old
host-focus launch plan70d3 remains preserved, unrun and superseded only by the
new independently hashed plan. The original courtesy plan311433 remains
unchanged and pending; no substitute acceptance is inferred from these tests.
