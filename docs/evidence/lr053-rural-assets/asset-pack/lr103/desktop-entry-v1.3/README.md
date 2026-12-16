# LR-103 · guarded New-only managed Linux desktop entry (v1.3)

**Separate verified source assembly only. No Godot process, native gameplay, APK, CI, PR, real profile, external writes or working Continue.** This supersedes the earlier source-review v1/v1.1/v1.2 entries, which remain unchanged. The full 829-file arbiter parent is still byte-exact; this adds only the accepted Solo receiver v2.1 scripts and four explicit desktop-entry project files. `project.godot` and the existing default `res://game/main.tscn` are bit-identical to the parent. Neither this entry nor its WorldCheckpoint changes become default.

| Evidence | Exact identity |
| --- | --- |
| Immutable arbiter parent | `dda628bacba165064d0129dd28c5d85759608018` / manifest `26f98e96bda734ca8ae62212b99eec498ebada07333c7b1c4393cc4d4788b2e1` |
| Accepted receiver v2.1 only | core `c647c1e239116b63c1727530a7b3317d2ac1276de6df5a6f15b5e24e51464f75`; intermediate source tree `95f163d6c68bf97b0e996ccec8276dd2d822ee1e` |
| Exact separate v1.1 tree | `0c9a617ddb9370a54f001a933ec18acb758b7b3f`, 835 files / 23,822,169 bytes; manifest `ac49d4be5af92c5657bf055729b1b4654aa895a056d88ff9098156fb5d1b1b8f` |
| Alternate scene | `res://game/lr103_desktop/desktop_entry.tscn`, desktop Linux only |

## Changed lifecycle and authority boundary

- The shell only operates as the exact `SceneTree.current_scene` and sole direct child of the actual root Window, including internal siblings. Root topology is watched proactively. A stock Main or another sibling is a terminal refusal for this shell, not a promise to control an outside process. Actual selected Main script identity and critical physical source hashes are checked before preparation and again just before mount. The external supervisor must still independently seal the entire candidate, native seat, actual profile and commit; marker, shape or matching source text alone grants no native authority.
- Track actual Window focus, application focus/pause and unpaused tree. A virgin shell may wait for initial foreground before presenting a menu. Once a menu attempt exists, application pause, focus loss, root replacement, extra sibling or an expired lease revokes scene/menu generations and closes the input path. A queued `requested` kickoff may not mount after loss or resume. Exact epoch, ticket, foreground, scene ownership, source and lease are checked around detached mount, before admission and during input/frame loops. Retirement brakes actual controls before altering viewport GUI state; old root input is consumed during deferred cleanup, and the previous Menu is disabled rather than receiving another queued callback.
- Quit-policy ownership is held by a weak reference to the exact sole current SceneTree. Deferred cleanup safely handles a retained detached shell, never restoring global flags, restarting a menu, or closing a successor. A still-authoritative synchronous exit may restore its own saved flags. The embedded pinned Menu cedes its duplicate global flag hook; normal stock Menu source is untouched. Null resource instantiation fails without trying to free null or leaving a request mounted. Late scope loss, a null/wrong detached Menu or invalid fixture namespace now go through the same deferred owned teardown; none can strand the shell by setting closed while holding quit policy. A stale callback in another run state does nothing.
- A plain hidden `SubViewport` (never `SubViewportContainer`) stays held through actual one-shot receiver placement and the exact synchronous menu signal. It begins accepting manual input only after a distinct process-frame drain and the exact live read-only receiver guard. The external shell never opens WorldCheckpoint or resident sidecar writers. Explicit Settings Save, if ever authorized in a native fixture, is a separate fixture-only preferences namespace, not a real-world persistence claim.
- **New is the only source path in this shell**, using independently verified empty numbered fixture metadata; there is no default overwrite or other-slot substitution. **Continue is terminally HELD**: a nonempty Continue marker refuses fixture opening and neither menu nor broker can mint a Continue request or attest a restored checkpoint. Shape, file hash or asserted native-success flags are not evidence. A future native Continue must bind distinct independently prevalidated bytes to lease/project/nonce/epoch/grant and prove actual stock restoration in a separately approved fixture. The exact receiver and historic Continue implementation are preserved without invocation.

No native timing, end-to-end default equivalence, control handling, scene semantics, rendering or actual write-fence result was measured. The historical optional `res://assets/characters/player_arms.glb` remains missing with the original fallback unchanged. Its separately approved hydration and rendering evidence stays held.

## Reproduce exact source-only stage

Use the exact historical foundation assembler, the already verified physical 829-file arbiter stage (project and both exact sibling receipts), and the accepted full Solo v2.1 source package. The following commands only assemble or reread source. No invocation grants permission to launch the result:

```sh
INPUTS=(--foundation-tools "$FOUNDATION_TOOLS" --parent-root "$ARBITER_SOURCE_ROOT" --receiver "$SOLO_RECEIVER_V2_1")
python3 -IB stage3.py plan "${INPUTS[@]}"
python3 -IB test_stage3.py "${INPUTS[@]}"
SCRATCH=$(mktemp -d /tmp/orom-lr103.XXXXXXXX)
python3 -IB stage3.py stage "${INPUTS[@]}" --scratch "$SCRATCH" --opt-in-source-stage
python3 -IB stage3.py verify "${INPUTS[@]}" --scratch "$SCRATCH"
python3 -IB stage3.py retire "${INPUTS[@]}" --scratch "$SCRATCH" --opt-in-source-stage
```

`integration` is an exact-source preflight that deliberately exits **2 / HOLD**. `stage` requires a new private scratch directory and atomically publishes the complete source after physical validation. `verify` checks all project bytes and mode plus both receipts. `retire` only renames a fully unchanged second derivative, never deletes bytes or mutates the original arbiter stage. Unknown input and either old receiver revision refuse. The author result is **1,448** exact controls in each Python mode, including 63 actual static interface/ordering anchors and 1,362 separately modeled guard cases. Without optional `--old-receiver` paths for the two old sources, 1,115 controls run. Five accepted/new GDScript files plus one separate unmounted detach fixture passed the standalone grammar parser; Godot semantics and actual Save/Continue were not exercised.

## Future launcher contract (not permission to execute)

An independently approved external launcher would need an exact reconciled published candidate, verified source/grants, a new isolated `/tmp/orom-lr103-desktop-<hex>` fixture, external sole lease, nonce, canonical private workspace and actual PID. `HOME`, XDG cache/config/data, actual `OS.get_user_data_dir()`, project path, source/arbiter tree and real receipt identities are checked. `entry-lease.json` must claim read-only fixture ownership with a bounded expiry and an *empty* Continue field. A private marker cannot create a lease or prove native safety. The broker never runs Godot, imports project cache, manufactures a controller permit or uses an existing profile. Native launcher evidence, asset hydration, all actual OS events and all writer/restore behavior remain separately held.

References: [Godot Viewport input](https://docs.godotengine.org/en/4.6/classes/class_viewport.html), [SceneTree lifecycle](https://docs.godotengine.org/en/4.6/classes/class_scenetree.html), [DirAccess](https://docs.godotengine.org/en/4.6/classes/class_diraccess.html).

Author allowlist: `README.md`, `stage3.py`, `test_stage3.py`, `entry.lock.json`, `desktop-source-receipt.json`, and `game/lr103_desktop/{desktop_entry.gd,desktop_entry.tscn,desktop_lease.gd,desktop_solo_broker.gd}` only. No raw stage, earlier tree, private run ID, or receiver package is part of this derivative's publication payload.
