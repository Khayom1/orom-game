# LR-130: independent rigid vehicle visual sequence parity

Exact owner directive `fa0ea686c45de4ea5f77693e38ef92ba97e20064`. Inputs are the public v2 wheel-opening art release `b6a011458cda6d88faa7b4540b2dc9a8e040f846`, exact staged mount manifest `239d16c2…`, and its lossless GLB result `fd2d09f7…`. The observed models are **eight rigid vehicle bodies**, not skeletons or blend-shape characters. This lane does not modify the published stage, art, physics, condition, profile, master, runtime custody, or stock. It makes no device, Android, road-test, or stock compatibility claim.

## Native control witness

**PASS:** exact public GLTF vs the production packer's GLB, official Godot 4.6.3 Linux x86-64 and Jolt at 60 Hz; two equal runs per format. Independent byte parser required all 40 paired embedded binary payloads and complete decoded GLTF documents to match before loading. The untouched published StageVehicle and Condition scripts ran identical forward, brake, reverse, left/right and LOD input sequences on the same staged registry and native flat test lanes. The GLB side only substitutes a separately written **lab-only** asset suffix/extraction adapter. It does not activate the sibling threaded residency policy. The joint deployed residency×driver/seat/animation path still requires its own native integration check.

Per complete run: 610 frames per exact model (4,880 car frames), 171,594 checked invariants, 280 near/far transitions, and 211 wheel phase-wrap events. Both near and far were active during moving periods, front steer and all four wheel phases came from actual published chassis telemetry, and shared near/far wheel transforms, seat marker and exact signed stage outputs were stable across format changes. All 4,880 frames feed per-model digests, with selected rows stored in the receipt. On the detached condition stand, the unchanged real Condition store supplied clean → light front → moderate side → severe rear at exact sequential frames; duplicate impacts and invalid cue changes were refused. The cue is the released **toy stand**, not a visible damage mesh newly bound to the cars.

Three deliberate corruptions independently failed the matching native gates:
- Reset a rolling wheel on a mid-motion LOD transition: phase retention failed.
- Offset a far-only wheel relative to the common roll: pose parity failed.
- Feed the wrong valid damage color/variant after a real condition transition: exact cue sequence failed.

Receipt `sequence_receipt.json` SHA-256 `94da43adb10f47247d1a2f789a14a785ee57fa09d608eae875c8000064618960`. Example observation: `/sequence/models/opel_astra_g/trace_sha256`. Snapshot columns in order: frame, far, driver inputs, stage frame, condition revision, fuel ml, odometer mm, drive permission, gear, longitudinal speed ×10⁵, nominal engine RPM ×10⁵, audio-load proxy ×10⁵, audio-overrun proxy ×10⁵, driven-wheel torque ×10⁵, seat XYZ ×10⁵, and four FL/FR/RL/RR tuples [steer rad ×10⁵, omega rad/s ×10⁵, wrapped roll angle rad ×10⁵, hub XYZ ×10⁵, grounded]. Summary counts only count validated samples; it is not a latency or draw-call benchmark.

## Synthetic fail-closed witness

A minimal original triangle is imported directly by Godot in four forms: rigid; actual two-joint skin; actual morph; combined skin, morph and real animation. It contains no vehicle, human/player rig, external texture, or commercial art. Two native runs agreed on 15° joint rotation at half-cycle, morph weight 0.50, and two animation tracks in the combined control. The exact production wrap primitive `lossless(raw_json_bytes)` admitted the valid rigid triangle and declined all three out-of-scope versions, no candidate output returned. The public pack CLI separately requires the exact eight-vehicle artifact pins. This is evidence of **fail-closed handling**, not compatibility with future rigs/morphs.

Receipt `synthetic_receipt.json` SHA-256 `ff2071ae35a698d524908d8223b5a5d70d387c0332c0993da0d98cc60a5572d8`. Exact production packer SHA-256 `3d0e04d600d11a9efaf3291ec2b1543e6105c7ee77f69a0c82599a5c70833459`.

## Replay

```sh
python3 -B -O run.py --godot "$GODOT_463" --source "$PINNED_V2_STAGED_ROOT" --packer "$LR130_REPACK_PY"
python3 -B -O synthetic_run.py --godot "$GODOT_463" --packer "$LR130_REPACK_PY"
python3 -B -O -m unittest -v test_receipts.py
sha256sum -c SHA256SUMS
```

Use `--candidate <already produced transport directory>` instead of `--packer` to test an exact candidate independently. Pass `--capture <new receipt path>` when recording rather than verifying frozen bytes. Import, drawing-resource extraction and sequence assertions are local headless simulation; no GPU output or physical-device verification is implied.
