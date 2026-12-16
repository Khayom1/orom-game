# LR-060 Bogiston family 01: integrated private pair witness

**Draft; exact combined native result pending.** This is an inspection fixture for the single planned Bogiston family 01 cattle pair, not a shipping world change. No scene, input, save, LAN, ownership, or release configuration is edited. The existing #61 inventory remains design-only. Stocking a station is not an animal feeding/feeding health simulation. There is no calf nursing, resource drain, livestock inventory persistence, real husbandry guidance, renderer/device claim, or unapproved second household.

## Source pins

Base [#30](https://github.com/Khayom1/orom-game/tree/e9421b6f6cc0d0ed65f31fcba5396abb15728cd9). The added dependencies are existing byte-identical sources/resources, not replacements:

- Exact [#59](https://github.com/Khayom1/orom-game/tree/b7ee146a7aa7a3542946aeb2fb129adb9d00ba52) supplies the station interaction contract only. Exact [#67](https://github.com/Khayom1/orom-game/tree/1891264e10febcc5815cfde2780d5c47798441e0) supplies the real full 4×3 m stall, 8×6 m outdoor run, split 1.8 m gates and four independent stations.
- Exact [#68](https://github.com/Khayom1/orom-game/tree/5bdce4876baf91b02f2bd94b5f0289edc1c29f89) supplies only the mover and scheduling code and cattle mesh/profile/rig (itself byte-identical to the relevant [#58](https://github.com/Khayom1/orom-game/tree/d27ed6fd2a3a04d0ec6a956fba1a23c071a12b6f), [#60](https://github.com/Khayom1/orom-game/tree/93911dafa3e3c16e148f23e9af0f083b300e5aa1) sources).
- Exact [#66](https://github.com/Khayom1/orom-game/tree/f3ee7f7195e99c68411e6c830617f1191e6189ea) supplies the authored age-specific skeletal gait; exact [#62](https://github.com/Khayom1/orom-game/tree/90e0652ac8cab66c0416d6175b420b35f85789ac) supplies standalone spatial Foley, original WAVs, import recipes and provenance.
- Exact [#61](https://github.com/Khayom1/orom-game/tree/2618c9a357dc02066c126d130999efbb51bd38a7) design inventory is verified before a private pair is admitted. No inventory row is changed or written back.

## Acceptance route

The only injected player position is the disclosed pre-runtime bootstrap just outside the front entrance. After that, the real Main player uses context/touch controls and ground movement. Station transfers are finite and species-separated; invalid actor/action, cap and closed gate are explicit negative checks. The explicitly marked offline actor fixture uses actual mover, rigid-world collision queries and slot occupancy. It attempts a physically closed door, verifies both actors can shelter under the original roof with full hull/rest boxes, return to different yard points and repeat the route under a later schedule context. If the two bodies, full envelopes or real controlled doors disagree, the exact probe fails: no nudging, clipping allowances, collision-mask changes, released migrations, route teleport or exhaustion loop.

Foley combines an actual sliding body step, a published authored support transition, a posed hoof ray to the stock floor and the real spatial pool admission. It does not produce a contact-force measurement or proof of audible audio from Dummy. Rendered frames and physical Android performance are outside this fixture.

Native command after the stock bakes/dependencies and original six WAV remaps are validated:

```sh
godot --headless --audio-driver Dummy --single-threaded-scene --fixed-fps 60 \
  --path /path/to/clean-private-checkout --script res://qa/lr060_family01_pair_fixture.gd \
  -- lr060-family01-pair-private-v1
```

Use a disposable external user directory. A missing or wrong marker refuses before instantiating Main; reports only to `user://lr060-family01-pair.json`. The opened draft does not validate loaded provider data or installation.
