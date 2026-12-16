# OROM Fleet v3.2 · applied leaf world-pose witness

**Local source proposal only. Independent review and native use remain HOLD.** The only prospective game-tree addition is two disconnected scripts under `game/lr116_fleet_v3_2`. No launcher or dispatcher is attached. The exact v3.1 author and peer packets remain unchanged.

## Closed source gap

The independent v3.1 review found that all four nominal rays, the mounted digest and even a 90-frame inert window could pass with a panel's **applied global physics pose** 0.20 m away from its scene node. The panel, AnimatableBody RID, shape index/owner, enabled node and owner, body-local transform, box dimensions and world all stayed the same. World body state and body-local shape registration are different observations.

This cut retains every v3.1 original actor, exact pilot/fleet/seat/role restriction, 17 stock script/scene pins, authored bay, shapes, local transforms, support eligibility, ray positions, ray masks and computed springs. It also reads the exact `project.godot` hash and checks 60 Hz and the explicit GodotPhysics3D setting. That setting alone is not runtime-backend or caller-phase attestation.

- The candidate reads `PhysicsServer3D.body_get_state(rid, BODY_STATE_TRANSFORM)` for the original selected rigid chassis and six original kinematic leaves, checking live instance, RID, space, World3D, mode and frame before and after the read. It refuses non-Transform3D or non-finite values. Applied chassis and scene chassis must agree. Each expected closed leaf frame is **that chassis physics transform multiplied by the exact authored local pivot**, not a value nominated by the panel or its server state. The scene panel, scene leaf and actual physics leaf must agree exactly with that derived frame. No pose tolerance is claimed. Neither a cached local transform, a queued kinematic target nor a convenient first agreeing observer sample substitutes for this check.
- The independently pinned mount projection now includes the phase contract, engine source revision and original project digest, while retaining original registration identity. Per-frame applied world poses are **not** hashed into the cross-frame mount. Each observation seals its frame, same World3D/space and selected body/leaf identities and exact poses before any ordinary callback. The same seal is re-read after height, area readiness, cell selection, each ray, ground readiness and water, and before returning and counting the frame. A different coherent pose in a later frame can start or continue under the original movement envelope; an apparent second result for the same frame only counts as a duplicate if even its exact seal matches.
- The grade, closed-pose, original ground and compression checks are still the *existing* nominal fixture. This does not certify actual stock tyre hit RIDs, nonzero physical wheel load, measured braking, a parking maneuver, a body without additional support, full bay occupancy, loader/loan mechanics, or runtime/device behavior. The stock four source actors are unchanged; the shared beach actor is not an owned bay. Historical “21 across visits” is not the current concurrent count.

## Phase and native hold

The pinned [main loop](https://github.com/godotengine/godot/blob/35e80b3a8822a9df9be390814b62f44c0a9c69e8/main/main.cpp#L4878-L4936) does 3D physics sync and query flushing before the [SceneTree physics-frame signal](https://github.com/godotengine/godot/blob/35e80b3a8822a9df9be390814b62f44c0a9c69e8/scene/main/scene_tree.cpp#L628-L652); then it processes nodes, ends sync and steps. [Tagged kinematic code](https://github.com/godotengine/godot/blob/35e80b3a8822a9df9be390814b62f44c0a9c69e8/modules/godot_physics_3d/godot_body_3d.cpp) separates the applied getter from a newly queued target; initial setup has a special immediate path, and subsequent updates may wait for integration. The stock leaf sets `sync_to_physics=false`, so [AnimatableBody3D](https://github.com/godotengine/godot/blob/35e80b3a8822a9df9be390814b62f44c0a9c69e8/scene/3d/physics/animatable_body_3d.cpp#L59-L79) does not copy the applied solver transform into the Node in this mode. A true engine “in physics” flag labels multiple phases; it does not by itself attest the proposed **post-sync, pre-node** boundary. Strict equality can legitimately refuse stale, pending or ordinarily out-of-phase state. No physics overwrites, forced sync or tuning are proposed.

`NATIVE_RECEIPT_SHA256` is blank. Moreover, the independent phase-attestation function **always refuses** because no approved dispatcher exists. Even supplying a digest alone cannot enable observation. No signature is issued or claimed. A subsequent independently approved supervisor would need to prove the isolated scene, exact build/backend, actual caller phase and admitted custody, with its own reviewed readback and precommitted registration before any use. This package does not add that supervisor.

The tagged server has a setter, but no bound read for the independent per-body shape-disabled bit. Node and shape-owner disabled checks remain, but the hidden bit is not observed and the nominal rays exclude these leaves. A currently matching applied pose cannot rule out a pending future target or an unobserved change restored inside a single boundary. Native seat, profile and save access, gameplay changes, media, Godot execution, networking, devices, builds, releases and publication remain out of scope.

## Reproduce source and inert checks

Provide the immutable v3.1 and independent v3.1 paths, local exact #90 bare Git objects, and the tagged reference files identified by SHA-256/Git blob in [the receipt](source-replay.json). The earlier peer directory supplies the animatable/body/collision references. Point to an existing standalone gdtoolkit 4.5.0/Lark 1.2.2 installation. The replay uses no parser disk cache or Godot.

```sh
set -o pipefail
python3 -IB qa/replay_fleet_v3_2.py \
  --v31 "$FLEET_V31" --peer "$V31_PEER" --stock-git "$EXACT_90_BARE" \
  --parser-dir "$GDTOOLKIT_DIR" --server-bindings "$TAGGED_SERVER_BINDINGS" \
  --native-server "$TAGGED_GODOTPHYSICS_SERVER" --main-loop "$TAGGED_MAIN_CPP" \
  --scene-tree "$TAGGED_SCENE_TREE_CPP" | cmp - source-replay.json
```

Repeat with `-IOB`. The inert adapter recreates the 12 exact v3.1 escapes and its 90-frame false window; all are held by the proposed readback. The 696 directed cases cover all original owned slots, all six leaves, every initial/provider boundary and both rotation and translation. The same suite tests stale seals, same-frame pose changes, hidden shape-disabled and queued-target limits, correct nonzero yaw, and a 90-frame coherent **inert** trace whose positions vary between frames. Syntax parsing is not native typechecking. The test harness inserts a surrogate attester only in its inert function dictionary, without changing the frozen GDScript or attempting to authenticate an actual native phase.
