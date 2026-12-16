# LR-119 · Independent traction contact freshness derivative

**Standalone evidence only.** This work neither edits the J2 packet nor mounts
anything in the game. It does not validate actual support, driver controls,
wetness, spring load, measured slip, driving, brakes, parking, a device or a
release. It is not a stock defect fix, and the counterexample does not prove a
live race.

## Exact input and observed discriminator

The immutable detached [J2 handoff packet](https://github.com/Khayom1/orom-game/tree/3d5560bd35d69cac5e694b1737969a8b5aeeff1b/docs/evidence/lr119-j2-transport-handoff)
is commit `3d5560bd35d69cac5e694b1737969a8b5aeeff1b`, tree
`7718553d004df73767261a4b99226e227a96c184`, exactly 22 additive evidence paths
over stock #90 `b4b69a392ca76e466fcdce5cdce02d6bed38a5a1`, tree
`c22088d6472efbd1a9651ac522fd330dc6aa524b`. Replay rehashes 10 exact
Git/SHA-256 preimage pins, verifies all 8 files from the traction freeze
against the allowlist, and checks its non-runnable admission. It calls
the exact detached Python `sample` routine on inert rows. No GDScript,
stock code, packet launcher or engine runs.

At #90, [vehicle.gd:443–488](https://github.com/Khayom1/orom-game/blob/b4b69a392ca76e466fcdce5cdce02d6bed38a5a1/game/vehicle.gd#L443-L488)
computes each surface from an accepted ray point, while a miss can leave an
old label. J2 explicitly separates the stored label and geometry from actual
collider, load and phase authority. Its intentionally non-runnable
source reducer allows one physics interval of point/pose phasing;
that allowance addresses plausible geometry, not writer freshness.

This fixture independently evaluates the narrow [Shore.surface threshold](https://github.com/Khayom1/orom-game/blob/b4b69a392ca76e466fcdce5cdce02d6bed38a5a1/game/shore.gd#L58-L63)
with non-water/track/camp priority checked for its four synthetic points.
After a 5.000 mm positive-Z body displacement at 0.30 m/s and 60 Hz, the
rear-left corner changes from −2.499995 mm to +2.500119 mm relative to
`waterline(-1)+7.6`. Identity and the other three surface labels remain the
same. This synthetic flat layout is not a placement, ray, or terrain record.

| Case | Actual source replay result |
|---|---|
| Exact J2 reducer, old coherent all-sand coordinates paired with the next body pose | Accepts the single-row description as sand; fitted origin is 5.000091 mm behind the exposed pose, within the phase allowance. |
| Exact J2 reducer, genuinely renewed four contacts | Rejects the row with `mixed_wheel_surfaces`, correctly requiring the single-surface window to stop. |
| New validator, stale individual wheel writer counters or all four previous tuples | `STALE_PATCH_WRITE`. |
| Stale coordinates **and** equal old labels retagged to new counters | `RENEWED_CUT_MISMATCH` against the separate writer cut. With no such cut: `NO_SEPARATE_PINNED_SOURCE_PAIR`. |
| Mutable reference swapped for the all-sand observation while retaining the independently held digest | `PINNED_SOURCE_PAIR_MISMATCH`. |
| Correct fresh mixed transition | The data binding passes; the single-surface window and native/wet claims still hold. |
| Truly stationary, byte-identical wheel coordinates on a newly bound tick/generation | Allows the one-surface source candidate only; does not confuse geometry equality with stale reuse. |

## Contract and trust boundary

The verifier independently purifies each observation/cut into immutable
records. Every pair binds the exact stock ID, `beach` slot 0, 60 Hz and 11
canonical lineage IDs, a stable writer epoch, consecutive observer/solver
ticks and capture generations. Each corner has its own writer tick and
generation, fixed FL/FR/RL/RR order, exact true hit, binary32 point/spin and
unclamped positive compression words plus an enumerated surface. Binary32
words are unsigned JSON integers in IEEE-754 bit order, not re-rounded
JSON floats. Unsupported water/wood labels and any nonzero beach wetness
or rain are held, even with a syntactically valid reference. No inferred
weather from sky, surface graphics or model μ is accepted.

A separate synthetic writer pair must be supplied with the **independently
held expected canonical SHA-256**. Neither changing timestamps on copied
labels nor copying current values into one's own reference establishes
trust. Both the prior and renewed cut must match the separate reference
exactly. The comparator is not a signed runtime capture, key store, time
authority, durable replay guard or cross-session custody mechanism. It
cannot detect a caller inventing both observations and the expected digest;
no alternate interface changes that boundary. Writer generation is a lab
contract, **not** a field available from the stock (non-admitted) reader.
A future native lane needs independent provenance over actual accepted-hit
writes at the relevant solver phase, custody, unchanged world/body/slot
identity and authorization. Geometry, exact classifier context, a whole
uninterrupted single-surface window and the J2 measurement restrictions
would still have to be validated separately.

`binding_verified` means the supplied immutable synthetic reference matches
the compared wire data. `uninterrupted_one_surface_source_candidate` only
screens this two-cut abutment; it does **not** endorse a full drive/park
sequence. The successful CLI exit code likewise denotes source binding only.
All outputs, including the bound dry positive, say
`HOLD_NO_NATIVE_OR_WET_AUTHORITY`. No claims of contact shape or RID, force
or physical slip are emitted.

## Reproduce

Python 3.10+ standard library and a local **read-only** exact Git object
database containing the handoff and stock commits. Scripts neither fetch nor
mount anything. Run from the standalone derivative branch root:

```sh
export PYTHONDONTWRITEBYTECODE=1
slug=j3-119-traction-freshness
p="docs/evidence/jarvis3/$slug"
python -IB "tests/jarvis3/$slug/test_traction_freshness.py"
python -IOB "tests/jarvis3/$slug/test_traction_freshness.py"
python -IB "$p/replay.py" --packet-git "$EXACT_LOCAL_GIT" | cmp "$p/receipt.json" -
python -IOB "$p/replay.py" --packet-git "$EXACT_LOCAL_GIT" | cmp "$p/receipt.json" -
python -IOB "$p/replay.py" --packet-git "$EXACT_LOCAL_GIT" --fixtures | cmp "$p/boundary-fixture.json" -
```

16 unittest methods (positive/negative cases, including per-slot malformed
controls and public CLI) passed in both modes. The trace and fixture replay
match byte-for-byte. The separately packaged fixture establishes its own
canonical digest, which the tests pin separately in source.

For direct CLI use, extract the fixture wrapper into separate files `prior_obs.json`
(the `cached_observation` field) and `source_pair.json` (the `source_pair` field).
The validator invoked with the exact fixture's pinned reference is:

```sh
python "prototypes/jarvis3/$slug/traction_freshness.py" prior_obs.json \
  --source-pair source_pair.json \
  --expected-source-pair-sha256 37e31012c380ba250d4de659fc2bf77aa999352ed0e48b2a5b54d040e2a66ee7
```

That call reports `RENEWED_CUT_MISMATCH` (exit 2). Supplying the actual renewed
fixture as the observation instead produces the bound mixed-surface source
receipt (exit 0, still held).
