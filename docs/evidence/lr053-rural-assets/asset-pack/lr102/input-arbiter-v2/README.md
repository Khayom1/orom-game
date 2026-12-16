# LR-102 · opt-in Main/ProductWorld input arbiter v2

Exact public [#90 base b4b69a39](https://github.com/Khayom1/orom-game/commit/b4b69a392ca76e466fcdce5cdce02d6bed38a5a1)
under the [LR-102 transfer](https://github.com/Khayom1/orom-game/commit/d8eed3e95dd37abbb869b0a371568a380a96ec4b).
This is a **reviewable source overlay**, not a merged game or verified
native run. This separate revision supersedes the held v1 review cut.
Reconcile the live and private J1 work, exact owners and
exclusive verification lease before integrating. No repository mutation,
APK, CI, expense, engine invocation, or private save access occurred.

## Why a second gate

In exact stock, writing `player.enabled=false` before placement is not
enough. `ProductWorld._physics_process()` calls `_update_input()`
every tick, `_phone_state()` calls it synchronously, and
`Main._toggle_settings()` directly writes both flags even when no
ProductWorld is available. That stock behavior is reproduced by the
executable source fixture. The original WorldCheckpoint can also set
the player flag directly; **not patched here**. It is an independent
input requiring the reviewed managed branch, which must keep both flags
false during restore, success receipt or failure.

This overlay makes Main the owner of the opted-in launch gate. With a
closed gate, Player and TouchControls are disabled before attachment
and re-parked after their real `_ready` behaviors. The independent
processing brakes stop Player physics, TouchControls input and
deferred button processing even if a legacy callback temporarily
changes an enabled flag. Queued movement/look/jump and pointer owners
are cleared. Product callbacks, deferred phone focus and Main actions,
settings/back/close and interactions must pass the same gate. Phone
input cannot be restored by a direct or delayed call before exact Main
admission, after revocation, or on an invalidated binding. Managed v2
does not instantiate the stock Phone at all, even after local input
admission. It captures and restores only the exact Player and
TouchControls processing choices, not forced defaults. Application pause, focus loss or
Product pause cannot admit input. None of these checks is a positive
native validation.

Unmanaged startup remains the original path: no preparation makes it
legacy, original Main and Product rules decide settings, phone and
controls; no changed save generation or behavior in that path. An
invalid **pre-attachment** opt-in is consumed rather than falling back
to the legacy Main. At late attach, a failed resident/receiver check
stays held and the compositor must discard that scene. Neither LAN
role creates the Main world or gets solo movement; the startup menu
owns lobby status. The old phone route cannot silently start LAN out of
a managed read-only solo scene.

The stock LanSession `_ready()` calls `_load_storage()`, which also
writes its profile. Merely blocking network input would not stop that
I/O. Managed v2 instead creates a memory-only offline status observer
(no socket, profile, permission, Ready caller, Phone or app startup),
which provides only offline role plus the narrow signals needed by the
unchanged dependent receivers. Cold managed rendering uses only Main's
viewport. The stock LAN constructor/attach and Phone bootstrap remain
in their original order in the strictly legacy helper.
This prevents those two startup I/O roots in the managed branch only;
it does not claim a complete inventory or universal no-private-write
property for every game system. Real Phone/LAN must remain excluded
until a separately reviewed root, exact storage ownership and verified
isolated data setup are available.

## Local compositor API

1. Before adding Main to the tree, create the exact managed checkpoint
   on the separately reviewed source. Call its `prepare_managed_start`
   with `"new"` or `"continue"`, canonical path and verified exclusive
   slot reservation. Stage Main with
   `prepare_startup_input(intent, ticket, canonical_path, slot_proof, owner_capability, detached_checkpoint, resident_guard)`.
   `slot_proof` is the exact lowercase SHA-256 of the verified reservation
   receipt; its contents/authority are the compositor's, not a filename
   existence guess. `owner_capability` is the same local RefCounted
   instance from the exact single-use menu receipt, never sent over RPC.
   New only accepts a verified distinct numbered slot 01–08; Continue
   may use the existing canonical legacy or numbered slot when its full
   selected save and resident protections are externally verified.
   `lan_host` / `lan_guest` require empty path/proof and no checkpoint;
   never instantiate Main for an actual lobby.
2. `resident_guard` must be the exact village adapter's
   `lock_resident_sidecar_before_attach`. It is called separately for
   `living_world` and `village_residents`, on the real detached nodes
   before either historical independent storage lane is touched. Both
   must prove `save_enabled=false`; Main keeps those flags guarded.
   Missing, substituted (including a differently scripted structural actor),
   or already attached checkpoint cannot reach legacy setup.
3. Only after actual same-ticket New placement returns `place_once`,
   or exact Continue finishes audited stock restoration and the actual
   selected checkpoint reports `restored`, call
   `admit_startup_input(owner_capability, ticket, path, slot_proof, expected_checkpoint, outcome)`.
   Continue's exact outcome is `checkpoint_restored`. New requires
   receiver status `held`; Continue requires `restored`. Menu button,
   source receipt, request queued, world data existence, and
   `checkpoint_owned` routing do not qualify. Late, repeated, reentrant,
   wrong owner/instance/path/proof/intent or LAN results cannot activate
   input. Resuming this input cut never admits or arms checkpoint
   writing. It continues to require the same **read-only** checkpoint,
   fenced resident sidecars and offline role. Lost binding or different
   role revokes input and cannot auto-reopen on a later offline status.
4. On an abort or a ticket supersession call
   `cancel_startup_input(owner_capability, ticket)` and clean up the
   held scene and its prepared checkpoint using their owner contracts.
   This input cut does not cancel a checkpoint's read transaction on
   behalf of the checkpoint owner. On a failed preflight simply keep
   the original menu and do not add a replacement Main.

Gameplay input, durable world writes, resident memory migration,
permission prompts, actual hardware fit and native scene ownership are
separate gates. Stock checkpoint v2 doesn't contain the standalone
LivingWorld relationship floats. Disabling both old resident sidecars
does not migrate those bytes or imply that the new slot may write.
This branch does not write legacy preferences; cold-start preferences
are owned by their separate receiver. This overlay does not alter
stock phone storage or its platform permissions. Exact native integration
must use an approved isolated user data root.

## Reproduction

Exact inputs in `preimages.json`. `build_exact_patch.py` is read-only,
emits only a unified patch for `game/main.gd` and `game/product_world.gd`.
The pure `game/lr102_startup_input_gate.gd` is the only standalone
runtime source addition. The offline-only observer is defined inside
the scoped ProductWorld patch. Never apply it blindly against moved sources.

```sh
python3 -IB build_exact_patch.py --stock "$EXACT_90" | cmp - handoff/startup-input-held.patch
python3 -IB qa/test_input_arbiter.py --stock "$EXACT_90" --parser-dir "$GDPARSE"
python3 -OB qa/test_input_arbiter.py --stock "$EXACT_90" --parser-dir "$GDPARSE"
```

The restricted executable source replay checks exact policy branches
and the interpreted callback fragments; it does **not** execute the
Godot engine or its asynchronous signal ordering. It explicitly tests
held and revoked direct phone-restore requests and structural
checkpoint rejection, plus exact stock and managed I/O split ordering.
Existing gdtoolkit standalone syntax parsing is not engine semantic processing.

To prepare an isolated future Godot replay, without applying the Main
patch or touching actual saves:

```sh
P=$(mktemp -d /tmp/orom-input-held.XXXXXXXX)
python3 -IB qa/prepare_native_replay.py --stock "$EXACT_90" --output "$P/fixture"
# Do not invoke Godot until an exclusive lease and permission are verified:
XDG_DATA_HOME="$P/data" XDG_CONFIG_HOME="$P/config" XDG_CACHE_HOME="$P/cache" \
  godot --headless --path "$P/fixture" --script qa/lr102_input_gate_native_test.gd
```

That future isolated run tests the pure authority and the stock Touch
`_ready`/processing behavior only. Then, separately, verify the exact
combined Main/ProductWorld/managed checkpoint and dual-resident guard
against the real held village placement and valid/invalid Continue:
frame + synchronous phone flush, settings/OS back, both partial
pause/resume permutations, a queued touch hold, role loss, mismatched or
freed receiver, old/canceled ticket, focus and valid input recovery.
Separate actual device, UI, native LAN, permissions, production saves,
APK and performance checks remain required.
