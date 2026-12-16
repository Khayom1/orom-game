# LR-123 B3 · tainted vehicle readiness and consumer freshness

**Detached component only.** The Godot fixture reuses, without edits, the exact LR-119 standalone physics project, body and specifications from 07144e70a89254677a387ec56243a34cfd677509. New code is an observation and commit barrier, not a second vehicle, new suspension model, or attempt to enable the stock J2 gate. All dependency pins and scope promises are in [contracts.json](contracts.json); replay checks actual Git objects and SHA-256.

## Fixture contracts

- The original test vehicle integrates with its normal parked command and stays on GodotPhysics3D. The observer samples **four fresh direct world queries** at the four existing wheel stations, requiring the expected toy floor RID, same space, finite point and current per-corner frame/epoch. The original body also reports positive modeled wheel normal loads and no chassis contacts. Model outputs are not observed tire force, and toy-floor ray hits do not establish actual tire or stock contact attribution.
- A retained same-process writer publishes a detached copy once per observed engine frame and local epoch; the consumer independently checks its exact object identity and a separate current input object/typed neutral park command. Invalid, unknown, skipped, wrong-world/stale-support, stale input or absent local permit denies the candidate. These are in-process fixture references, not authenticated authority, driver permission, or portable credentials.
- A registered local change increments a taint revision even if restored before return. The consumer first previews a cut. The retained writer must then supply a fresh final direct support cut in the same phase. The final cut must match the original cut and pass the same support checks. A denied, unconsumed, discontinuous or stale step resets the streak; **three consecutive clean cuts** in the same epoch permit one *synthetic diagnostic*, never an action. Duplicate same-frame calls cannot manufacture extra clean cuts.
- Registered in-provider and post-preview disturbances each moved the toy marker **0.25 m** and restored it before final comparison. Both endpoint transforms matched, both writes were recorded, and both candidates held. A deliberately **unjournaled persistent support change inside the provider** yielded four initial rays and zero at the final re-ray, so that frame held too. Three external floor-off frames had no support. Restoring the floor did not immediately release the moving body; actual reentry again required fresh settled cuts. The fixture also exercises stale producer/input/epoch, missing permit or final writer, wrong current corner stamp and dropped or replayed samples.

This local taint journal sees only instrumented writes. Arbitrary unregistered writes restored between observations, changes after the barrier, or pending/hidden PhysicsServer state not available in this cut are not generally attestable. The prior fleet proof's observed hidden-bit and queued-target holds remain. Matching snapshots, the engine physics flag, this local object token and SYNTHETIC_READY never authorize a stock mount, movement, repair, state persistence or a real lease.

## Consumer readiness and identity hold

The replay reads the following exact prior components as independent contracts; it does not connect them to the new gate:

| Prior component | Runtime-independent check |
| --- | --- |
| LR-119 fleet pose | Preserves the prior hidden-disabled bit and queued-target holds, and the baseline that endpoint equality missed a restored change. |
| LR-122 telemetry + LR-119 condition | Original pinned synthetic lr122:bridge-01 trace yields an eight-second sample with 33 m path, 20 m requested-throttle proxy, and 9 m requested hard-brake proxy; exact model advances its original fixture once and refuses the duplicate. No actual load inferred. |
| LR-122 condition envelope | Its fixture: domain accepts its own detached candidate, refuses a stale storage revision and real save prefix, and rejects original telemetry bridge identity. |
| LR-122 workshop CAS | Existing disposable demo and rollback reproduce exactly. Stale vehicle generation rejects without changing its fixture state. Its lr122:fixture- domain rejects the original telemetry bridge identity. |

**Hard hold: no shared vehicle identity or custodian mapping.** Those three fixture namespaces are not aliases. The new toy emits no old telemetry sample, condition envelope or service order. A separately approved actual custodian must register the exact original vehicle, world, writer and current epoch to stable condition/service identity, prove authentic scope and authority, and pin sample generation, condition revision/hash and vehicle/workshop generations before an authorized write. No caller retag, synthetic stand-in, real save, parts/economy operation or stock deployment is authorized here. J2/J4 ownership and runtime permission remain separate.

## Reproduce

Use Python 3.11+, the read-only exact Git object store, and official Linux x86-64 [Godot 4.6.3](https://github.com/godotengine/godot-builds/releases/tag/4.6.3-stable), 4.6.3.stable.official.7d41c59c4, SHA-256 f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3. All native runs use disposable roots and isolated state/config/cache directories, using the same exact authored byte snapshot. The old workshop CAS only writes in its own disposable lab database.

    P=prototypes/jarvis3/j3-123-vehicle-readiness
    T=tests/jarvis3/j3-123-vehicle-readiness
    python -B "$P/replay.py" --git-dir "$EXACT_LOCAL_GIT" --godot "$GODOT"
    python -B -m unittest discover -s "$T" -p 'test_*.py' -v
    python -BO -m unittest discover -s "$T" -p 'test_*.py'

Four fresh native replays produce the same quantized [receipt](receipt.json): 95 cuts, 20 explicitly held boundary cases and zero real authorizations. The optional --receipt PATH writes only the requested evidence file. This is headless semantic/physical toy support evidence, not rendering, stock integration, APK, device, performance, real user save, real service or release evidence.
