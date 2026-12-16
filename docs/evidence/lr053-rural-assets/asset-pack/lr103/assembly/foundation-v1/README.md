# LR-103: reconstructed OROM source foundation

**Assembled Godot project source, not a verified playable build.** [LR-103](https://github.com/Khayom1/orom-game/blob/3698a430fc7f8ff08ac03f7023f3a3198e061742/LIVE_REQUESTS.md) authorizes continuing from accessible verified evidence; this assembly reconstructs every byte of the exact [historical public #90](https://github.com/Khayom1/orom-game/commit/b4b69a392ca76e466fcdce5cdce02d6bed38a5a1) baseline, not any private/current tree. It writes only into an explicitly selected new isolated scratch tree, never runs Godot, and does not modify or merge an external branch.

## Exactly what was staged

- The complete historical base: **812 blobs / 23,566,620 bytes**, Git tree `c22088d6472efbd1a9651ac522fd330dc6aa524b`. The assembler reads only the named commit from a bare object store, disables lazy fetching, checks commit bytes, recomputes all Git blob identities and file modes, and independently reconstructs the root tree. It does not checkout, initialize, fetch or run Git hooks.
- **16 additive** Godot module/scene/corpus files from the four exact accepted lanes, plus checkpoint policy and legacy relationship bridge. Their private runtime paths are not overridden, mounted or activated. A **single exact nine-hunk reviewed patch** changes `game/world_save.gd` only, from SHA-256 `4bccf272b1a3bea2b40e0cee00a00019d6815b88b7610f69716a004f2aafabeb` to `fd7db59ce3d2b45c205f3bcca39273dfd7d4cabf3ce9c8a74a616dc9b457e7f4`; no fuzzy or alternative preimage is accepted.
- Result: **828 files / 23,738,647 bytes**, source tree `3e6c0f04835de982ab9ac30e17a6382577307de9`, complete sorted file manifest SHA-256 `609df9036056dfd000a596d49edb268b2ed08cdc22b7510976ddd7eabdc852d6`. The default scene stays `res://game/main.tscn`. `project.godot`, Main/ProductWorld, stock LAN, residents, player and touch scripts remain byte-identical. The checkpoint derivative defaults to the original legacy path unless explicitly managed later. No runtime caller of `admit_managed_solo` is included; its existing optional method remains uncalled. The optional legacy bridge does not persist or replace real saves.

The input lock pins 90 exact source/evidence files in seven named input folders, with every Git blob, size, and SHA-256. The 16 early base preimages are cross-checked against the 812-file reconstructed tree. Component origins:

| Lane | Exact source-only publication |
| --- | --- |
| Village | [`69432eae`](https://github.com/Khayom1/orom-game/commit/69432eaea5f79a9b4d0a1de514861b37e6639320) |
| LAN v2 | [`8ed819de`](https://github.com/Khayom1/orom-game/commit/8ed819de6afc63da540a7e416cab421b20fa8bd9) |
| Menu v3 | [`326613e9`](https://github.com/Khayom1/orom-game/commit/326613e95d31ff640d1da04733f39d4c8b8e65f9) |
| Captions v2 | [`780b96dd`](https://github.com/Khayom1/orom-game/commit/780b96dd8d5342334182140685a2074ed3650bc8) |
| Optional WorldCheckpoint gate | [`e9fbe20f`](https://github.com/Khayom1/orom-game/commit/e9fbe20fbaaa6140c5ec10ceffb35f7961be6ac5) |
| Optional legacy relationship guard | [`b886f1a5`](https://github.com/Khayom1/orom-game/commit/b886f1a5ab9139c7d7a5f234e783f33c245a64b9) |

The separate Main/ProductWorld input arbiter and startup receiver are **not** applied in this immutable foundation. The historic village presentation patch is also not applied. Asset/catalog source plans are not physical placement, rendering or A35 acceptance.

## Replay in dedicated scratch only

Supply the read-only bare Git object store for the named public commit. Set `PRIMARY` to the directory containing only `base`, `village`, `lan`, `menu`, `dialogue`; set `GUARDS` to the directory containing only `checkpoint` and `legacy`. In each, populate the relative paths from the exact Git commit listed in `assembly.lock.json`. Extra, incomplete, wrong-version, symlinked, hard-linked or disguised inputs are refused.

```sh
python3 -IB assemble.py plan --stock-git "$BARE" --primary "$PRIMARY" --guards "$GUARDS"
python3 -IB test_assembly.py --stock-git "$BARE" --primary "$PRIMARY" --guards "$GUARDS"
SCRATCH=$(mktemp -d /tmp/orom-lr103.XXXXXXXX)
python3 -IB assemble.py stage --stock-git "$BARE" --primary "$PRIMARY" --guards "$GUARDS" --scratch "$SCRATCH" --opt-in-source-assembly
python3 -IB assemble.py verify --stock-git "$BARE" --primary "$PRIMARY" --guards "$GUARDS" --scratch "$SCRATCH"
python3 -IB assemble.py retire --stock-git "$BARE" --primary "$PRIMARY" --guards "$GUARDS" --scratch "$SCRATCH" --opt-in-source-assembly
```

`plan` is read-only. `stage` validates the files again before one atomic publication of `orom-source-candidate/project/`, `source-manifest.json` and `assembly-receipt.json`. `verify` rechecks the full physical tree; `retire` applies only to exact untouched staging and renames the complete candidate to the inactive location without deleting its bytes. Unexpected cache, manual change or receipt corruption refuses exact retirement. These are scratch source transactions, not power-loss or hostile concurrent-UID guarantees.

**Do not open or launch this project with an existing HOME, user profile, or shared Godot process.** The deliberately unmodified historical project name may resolve to the normal historical `user://` paths if someone launches it outside newly verified native isolation. This assembler never reads those paths, never runs the staged project, and leaves synthetic old saves/sidecars outside scratch unchanged. Later native QA needs the single authorized isolated lease, an explicitly separate private user-data directory and a separately reviewed input/receiver binding. The `integration` operation returns exit 2 with machine-readable runtime, writer, native and device holds even when every byte matches.

Only `README.md`, `assemble.py`, `test_assembly.py`, `assembly.lock.json`, and `source-assembly-receipt.json` are the source deliverable. The 828-file scratch project, input blobs and private local outputs are not publication payloads.
