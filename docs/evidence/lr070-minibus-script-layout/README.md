# LR-070: minibus class packaging, phase 1 (diagnostic)

**Passive source checkpoint. Not a product code change, measured improvement, or release.**
Stock #38: `f5a17e69f716eb12f6d90bfa97c8aa8c53fa79e8`. No dependency on failed #47, #51, or #73. #84 found 55.409 ms in one cold Script load and 32.814 ms in the original build inside one instrumented desktop run; different process I/O counters prevent that pair from measuring probe overhead. Those are not Android costs.

## What changes in the scratch treatment

A source transformer accepts only the two exact stock SHA-256 blobs. In the private overlay it replaces the single `const Coach = preload(…)` with the same Coach declarations and bodies as a lexical `class Coach extends RefCounted`. The art remains authored only in the original stock file. The generator checks exact reversal of the rider script, exact reversal of the nested art source, and a dependency multiset difference of precisely one edge. The original art file remains untouched, including in the treatment tree. That intentionally keeps historical diagnostic hashes and avoids deleting a private path while source and package behavior are being proved. Except for the explicitly scoped overlay, all other engine inputs must be equal; the tool doesn't prove whole-tree provenance.

There is no `game/model.gd` change, eager load, cache, rescheduling, graphics or audio quality change, new art file aside from the original, simulated efficacy, or change to save and movement logic. Do not install or package the overlay outside an isolated experiment.

## Reproduce the passive gate

```sh
python3 -B tools/tests/test_lr070_minibus_script_layout.py -v
python3 -B tools/lr070_minibus_script_layout.py /path/to/exact-stock /tmp/new-unique-output
```

The 5 pure Python cases cover byte reversal, deterministic emit, exact input pin failures, unsafe destinations, and symlinks. The output only contains `game/passenger_minibus.gd` and `source-receipt.json`, which still says native/packed/performance are unverified. No existing files are overwritten.

## Native parity, packaged parity, then latency (pending)

1. Independently prepare clean exact stock and treatment directories, identical authorized runtime asset/import bytes, isolated HOME and exact Godot 4.6.3 binary. Place the same QA fixture in each (never alter Product Main to expose QA). Apply the single overlay in treatment only; retain original art file in both and externally verify it byte-identical. Launch two independent headless processes:

   ```sh
   godot-4.6.3 --headless --audio-driver Dummy --single-threaded-scene \
     --path "$ARM_ROOT" --script res://qa/lr070_minibus_script_layout_test.gd -- "$ARM_FLAG"
   ```

   Use `--stock` and `--treatment` respectively. Require exits 0, no scene/script/render errors, two populated palette rows, identical complete digests, geometry/surface/shape/light/audio counts and preserved door movement/anchors. Stock must show external art script cached immediately after first load; treatment must show that it remains cold. The structural fixture freezes an isolated rig for determinism and is not evidence of successful driving, travel, timing, or Main activation. Run the unchanged stock player-oriented minibus and ordinary fleet fixtures separately after parity; do not claim these are replaced by signatures.
2. Repeat parity with **data-only, locally exported** Godot pack(s), never an APK, never signing keys, distribution, an engine fork, or network. Verify actual compressed `.gdc` entries and `.gd.remap` content for the minibus in both Android-preset exports; if no valid configured pack export is available, keep packed parity blocked. Allowlist only the QA fixture in disposable export inputs, or invoke it separately from a verified isolated pack. Do not make the production exclusion less strict. Record exact pack, asset and fixture hashes and pack size. The original #38 Android preset doesn't set script export mode. Godot 4.6.3 [loads absent mode as compressed tokens](https://github.com/godotengine/godot/blob/4.6.3-stable/editor/export/editor_export.cpp#L312), [creates compressed tokens in the export plugin](https://github.com/godotengine/godot/blob/4.6.3-stable/modules/gdscript/register_types.cpp#L76-L100), and [still parses binary tokens at runtime](https://github.com/godotengine/godot/blob/4.6.3-stable/modules/gdscript/gdscript_cache.cpp#L73-L83). It is not ahead-of-time bytecode. A loose `.gd` timing is not packaged or device timing.
3. Only if both parity levels pass, compare fresh processes in alternating stock/treatment order and identical licensed inputs, ordinary player start-to-first **accepted movement**, stocked first bay, next real bay and return, equal auxiliary activations, actual route totals, cold/return captures, p95/peak frame times, and retained/peak RSS. Preserve load readiness and all gameplay input; no preloading or omission of auxiliary work to improve timing. Keep raw engine logs, paired host measurements, bounded process caps and onset milestones. If the removed edge is not a net benefit or simply moves work, reject Phase 1 and leave stock files unchanged. No handset FPS, shipping or optimization accepted here.
