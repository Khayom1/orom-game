# LR-119 · detached synthetic fleet-pose fixture

This is an independent, additive Godot experiment derived from the *questions* in J2's inert fleet-v3.2 packet. It does not import, run, copy into a project, enable, edit, or substitute for that observer. It does not contain a real fleet, parked vehicles, player/session/seat data, placement, or authority code.

The packet was read-only at `3d5560bd35d69cac5e694b1737969a8b5aeeff1b`, tree `7718553d004df73767261a4b99226e227a96c184`. The runner verified its fleet README, native hold, observer, and prospective readback fragment by exact SHA-256. The native hold has no authority receipt/current seat or approved actions. It remains unchanged. This probe is native execution of this **toy** on official Godot 4.6.3, not certification of J2's proposed approved build, dispatcher, or phase in the stock game.

## Experiment

The new fixture builds one rigid box, one panel under it, and one independently identifiable animatable box leaf with `sync_to_physics=false`. The closed pose is computed from the chassis's **applied global** PhysicsServer transform and a known local pivot. Its reference is deliberately yawed 90°, with binary-representable offsets so exact equality is practical in this controlled experiment; no position tolerance or numerical guarantee for general scenes is claimed. A separate decoy has its own real registered RID. A second World3D has an actual separate physics space. A narrowly masked ray can hit only the toy leaf. No stock asset or author callback is loaded.

The fixture observes the physics-frame signal it connected and its own later Node callback. Both are flagged by the engine as “in physics” for the same frame. Only its own synchronous signal callback opens the test latch, and the later callback sees that latch closed. This documents the **test harness boundary** and the insufficiency of the engine flag by itself. The latch is not independent phase attestation for arbitrary call sites, custody, trust, or a way to enable J2.

| Control | Actual observations in the toy engine |
| --- | --- |
| Coherent initial scene | Exact nonzero-yaw pose and server shape registration match. Toy ray hits. |
| Stale frame, swapped RID, altered local shape | Rejected as stale frame, RID mismatch, and shape registration mismatch, respectively. |
| Real mid-provider scene change, space move, deletion pending | Pre-read matches. Post-read rejects wrong scene pose, wrong server world/space, or queued deletion, respectively. |
| Queued server-only 0.25 m offset | Same-callback old applied pose and unchanged scene match. Next frame **0.25 m applied error** rejects, even though scene error is 0 and original RID/world/local shape match. Restoration returns to match. |
| Server-only pure rotation | On the next frame, position error is 0 but the applied x-axis differs by 1.4142 (unit-vector distance for 90°); rejected. |
| Transient scene change restored inside provider | Adverse midpoint measured by extra fixture instrumentation; endpoint-only before/after reads still match. |
| Server-only shape disabled | No bound per-body shape-disabled getter found. Scene disabled flag stays false, pose/local registration still match, yet the toy ray loses its hit. Hit returns after restoration. |

“Match” is deliberately not styled as native acceptance. An applied read only sees the applied pose at that observation; it cannot prove there is no already queued future target, invisible hidden bit, or transient change between observations. The ray here makes the toy hidden-bit consequence observable; it is not one of the stock nominal tyre rays, a load attribution, real parking evidence, an active observer authorization, or an instruction to modify the J2 hold. No integrated world, device, performance, APK, PR or CI runs were used.

## Replay

Use Python 3.11+ and the exact official [Godot 4.6.3 Linux x86-64](https://github.com/godotengine/godot-builds/releases/tag/4.6.3-stable) executable at `$GODOT`. The runner verifies version and binary SHA-256 `f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3`.

```sh
python tests/jarvis3/j3-119-fleet-pose-fixture/replay.py --godot "$GODOT"
python -B -m unittest discover -s tests/jarvis3/j3-119-fleet-pose-fixture -p 'test_*.py' -v
```

Optional `--packet-git "$DETACHED_PACKET_GIT_DIR"` verifies the original Git packet read-only; no checkout, network, or execution of packet code. Optional `--receipt PATH` writes a new receipt. The project uses a disposable copy and isolated XDG folders. The engine entry point is `--headless --fixed-fps 60 --script res://fixture.gd`. Five fresh engine runs produced identical quantized records, with independent decode and exact scope-guard tests. See [the captured result](receipt.json).
