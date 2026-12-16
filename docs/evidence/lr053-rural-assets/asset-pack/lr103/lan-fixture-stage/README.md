# LR‑103 · physically staged standalone LAN fixture

**Exact source admission only. No native run, seat, socket or user profile.** This project is a separate **LAN fixture**, not the integrated world or the solo startup candidate. Its immutable public baseline is [historical #90](https://github.com/Khayom1/orom-game/commit/b4b69a392ca76e466fcdce5cdce02d6bed38a5a1); its additions are from [accepted LAN v2](https://github.com/Khayom1/orom-game/commit/8ed819de6afc63da540a7e416cab421b20fa8bd9) and the reviewed [LR‑103 fixture publication](https://github.com/Khayom1/orom-game/commit/2a4186119f045fd797907b59ae5c0ef4f212a2fe). No live branch, provider, desktop, startup menu, solo save code, or checkpoint input was changed.

## Exact candidate

- `frozen-stage/project/` contains **816 verified files / 23,621,484 bytes**. All 812 historical #90 paths, including **221 tracked assets**, three executable modes and the original `project.godot` / Main route, are byte-exact. Only `game/lr099/{lan_beacon,lan_group_session,lan_lobby_policy}.gd` and `qa/lr103_lan_native_fixture.gd` were added. No implicit/extra assets, hydrated files, cached imports, runtime override, generated bake or save has been assumed or staged. If native runtime discovers an absent generated dependency, stop and obtain a separate review; never silently borrow one from the live project.
- Source manifest SHA‑256 **`2eb73a47fd5d6bdd783334b348abec77d86b323d148f5be424fa895fa119d46f`**. Physically reconstructed Git tree **`2f480c7eec4ff8a9703393e8fa7fda92741e0969`**. Its deterministic, real **local-only serialized Git commit object** is **`5cc25ae3aea04a16fddec53878b2c5537bad31b3`**, parent exact #90. See `frozen-stage/isolated-fixture.commit.raw`. It is explicitly not a branch, remote publication, recovered private tree, or merged source.
- True source admission is `frozen-stage/assembly-receipt.json`: the recipe will not create it before a complete physical readback; independent verifier also recomputes both historical and derived Git trees from materialized bytes against [public Git object pins](public-staging-pins.json). Do not accept an old manifest for altered/prepared world sources. This stage retains the original Main declaration; only a future scoped launcher alters the **isolated scratch copy** to select the fixture directly and disable app logging and Main route. No fixture startup or defaults were activated here.

## Bounded LAN launch handoff

`launch_exact_lan.py` is an additive stand-alone derivative of the frozen LR‑103 native-seat v1 launcher, not a change to that v1 package. Reproduce with `build_lane_launcher.py --preflight "$NATIVE_V1" --emit source`; the corresponding `lan-launcher-bounds.patch` is byte-replayable. This derivative accepts **only** the manifest above, exact LAN case `lan-single-process-full-v1`, script `qa/lr103_lan_native_fixture.gd`, user argument `full-v1`, and **one** eventual engine process with the previously fixed 85-second outer bound. Copy its pinned shared-domain reference alongside the derivative when handing it off; that reference cannot grant a lease.

The LAN-only child pipe retains **at most 49,152 bytes**, including stdout and stderr, even if a child produces more before the monitor can poll. The strict post-exit parser additionally demands one banner and five ordered successful scoped checks without a world/physical-device/external-network claim. This complements, not replaces, the positive out-of-band launch receipt and verified real executable/source/hardware scope. Zero exit without matching authenticated evidence is not test acceptance. Top-level fixture sidecar records are not part of the staged Godot project.

## Reproduce read-only verification

```sh
python3 -I -B build_exact_lan_project.py verify --baseline-bare "$PUBLIC_90_BARE" \
  --lan "$EXACT_LAN_V2" --harness "$EXACT_PUBLISHED_HARNESS" --output "$FROZEN_STAGE"
python3 -I -B verify_lan_fixture_stage.py --stage "$FROZEN_STAGE" --scratch "$DISPOSABLE_SCRATCH_PARENT" \
  --native-v1-launcher "$NATIVE_V1" --baseline-bare "$PUBLIC_90_BARE" \
  --lan "$EXACT_LAN_V2" --harness "$EXACT_PUBLISHED_HARNESS"
```

Use `stage` instead of `verify` only for a completely new isolated output path. The public bare repository is read only; no fetch, checkout, Git/index/object/ref write, or cloud seat allocation occurs. The supplied physical staged copy is separate from any candidate integration root.

Local synthetic controls: **40**, including corrupt accepted source, wrong/missing historical source, aliased/injected path, reuse, wrong fixture or manifest, no lease, and 49,152/49,153-byte boundaries. The bounded output loop was exercised using an inert simulated child, not a Godot or networking process. Still held: independent native seat and exact official executable authority, working private network namespaces plus fresh profiles, actual five native loopback observations, and separate gameplay/Wi-Fi/A35/Android evidence. No APK, CI, PR or release.
