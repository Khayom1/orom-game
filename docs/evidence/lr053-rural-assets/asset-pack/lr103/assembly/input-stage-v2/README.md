# LR-103: separate input-arbiter source derivation

**Exact 829-file Godot source tree, inspected on disk; no native runtime, startup activation or writer admission.** This is a fresh derivation of the immutable [historical #90](https://github.com/Khayom1/orom-game/commit/b4b69a392ca76e466fcdce5cdce02d6bed38a5a1) foundation `3e6c0f04835de982ab9ac30e17a6382577307de9` under owner [LR-103](https://github.com/Khayom1/orom-game/blob/3698a430fc7f8ff08ac03f7023f3a3198e061742/LIVE_REQUESTS.md). It does not recover private J1 files, mutate the first staged project, or share that workspace.

- The selected [arbiter v2 publication](https://github.com/Khayom1/orom-game/commit/275b2df76fc5875f0e5bba9d1c5024011918ff3a) is bound by exact tree `c8657100c5b8d50ea29009e4c577dea869d28de2`, nine package-file identities and patch SHA-256 `6ec2f9855318461fd76a61e4b5da0c3c6cec6eb871b10e2a57f76acb4d8493d4`. Two authorized target preimages still equal stock; apply precisely 13 Main and 10 ProductWorld hunks with zero fuzz and add `game/lr102_startup_input_gate.gd` only. Target postimages were independently reproduced with GNU `patch --fuzz=0`. No other foundation byte changes.
- The reviewed context names nine #90 source files. Eight exactly match the foundation. The sole difference is **not a patch edit target**: original stock WorldCheckpoint SHA-256 `4bccf272b1a3bea2b40e0cee00a00019d6815b88b7610f69716a004f2aafabeb` remains independently verified against immutable Git; the staged context must instead be the approved [e9fbe20 checkpoint derivative](https://github.com/Khayom1/orom-game/commit/e9fbe20fbaaa6140c5ec10ceffb35f7961be6ac5) `fd7db59ce3d2b45c205f3bcca39273dfd7d4cabf3ce9c8a74a616dc9b457e7f4`. This narrow dependency rebind requires the exact held/restore APIs and never modifies the derivative. Both hashes, target scope and six source witnesses are recorded; any other context mismatch refuses.
- Final tree `dda628bacba165064d0129dd28c5d85759608018`, **23,753,234 bytes**, complete source manifest SHA-256 `26f98e96bda734ca8ae62212b99eec498ebada07333c7b1c4393cc4d4788b2e1`. `project.godot` and its `res://game/main.tscn` entry are exactly unchanged. The new gates in Main/ProductWorld are opt-in source only; the ordinary default is still the original legacy path. A startup receiver is not attached or activated.

## Durable writers remain separate

The source arbiter requires the actual managed WorldCheckpoint to remain held/restored with `enabled=false`, both resident sidecars fenced, and an offline role plus the same owner/scene/slot proof. The approved `admit_managed_solo()` implementation is preserved as a definition in the guarded checkpoint, but a managed receiver cannot call it before or after input admission to satisfy both contracts: it changes the held status and can arm timer/pause/close writes. The limited static check excludes that exact preserved declaration and refuses literal calls or quoted references in game scripts; it does not prove dynamic engine reachability. Do not attempt any writer admission from this tree. Legacy default save behavior is unchanged and untested; never start this source tree with an existing user profile or unverified native lease.

## Reproduce

Use the exact five-file foundation assembly package, plus its already verified `orom-source-candidate` directory, the original public stock Git object store, the same two exact input folders, and the separate accepted arbiter bundle preserving `arbiter.lock.json` paths. The derivation verifies every byte/mode of the physical parent before using it, then recomputes again before publishing. An edited parent, copied program lock, fuzzy/overlapping patch or mixed source refuses. Set `OPTIONS` as a shell array, replacing the variables with verified isolated locations:

```sh
OPTIONS=(--foundation-tools "$FOUNDATION_TOOLS" --foundation-root "$FOUNDATION_ROOT" --stock-git "$BARE" --primary "$PRIMARY" --guards "$GUARDS" --arbiter "$ARBITER_INPUT")
python3 -IB derive_arbiter.py plan "${OPTIONS[@]}"
python3 -IB test_arbiter_stage.py "${OPTIONS[@]}"
SCRATCH=$(mktemp -d /tmp/orom-lr103.XXXXXXXX)
python3 -IB derive_arbiter.py stage "${OPTIONS[@]}" --scratch "$SCRATCH" --opt-in-source-assembly
python3 -IB derive_arbiter.py verify "${OPTIONS[@]}" --scratch "$SCRATCH"
python3 -IB derive_arbiter.py retire "${OPTIONS[@]}" --scratch "$SCRATCH" --opt-in-source-assembly
```

Read-only `integration` returns **2 / HOLD** even with exact inputs. Verify compares the complete staged source, modes and both receipts. An opt-in retirement renames only the exact second stage, never deletes the source or touches the parent. Any altered candidate or occupied scratch refuses. Both Python modes produced the same 56-control receipt, including precedence, arbitrary patch refusal, second-stage atomicity and unchanged synthetic old saves. All 18 affected GDScript files also parsed with the standalone `gdtoolkit 4.5.0` parser; this is syntax checking, not native compilation or proof of playable startup, LAN, captions, A35 or release.

Allowlist: `README.md`, `derive_arbiter.py`, `test_arbiter_stage.py`, `arbiter.lock.json`, `arbiter-source-receipt.json` only. The physically staged project, old foundation, input bundle and local temp receipts are not publication payloads.
