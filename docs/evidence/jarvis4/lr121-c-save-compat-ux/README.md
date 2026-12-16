# LR-121 C · Native save compatibility preview

A standalone Tajik Godot Control fixture for the save compatibility and
loading/recovery portion of LR-121 C. It has no game project dependency,
does not open any save, and has no stock path, host call or persistence
API. It changes neither world state nor real settings. It does not
replace J4-016's standalone web flow, integrate with stock Continue, or
claim compatibility with any real save format.

## Try it

From the repository root on Linux, with local Godot:

    slug=lr121-c-save-compat-ux
    runtime="$(mktemp -d)"
    export XDG_DATA_HOME="$runtime" XDG_CONFIG_HOME="$runtime" XDG_CACHE_HOME="$runtime"
    godot --path "tools/jarvis4/$slug"

The temporary XDG directory keeps Godot's own app-directory initialization
isolated. Project file logging is disabled. The fixture scripts have no
save path, network request, file reader, file writer, resource loading by
input, or host dependency.

- Open a current fixture or a supported legacy fixture. The two manual
  loading steps show 1 of 2 and 2 of 2. Cancel either step; no background
  work or save is left behind. Hiding or detaching the Control cancels
  an in-progress load or backup review. On return the same fixture is
  shown at its summary and needs a fresh user action.
- For a fixture whose primary is unreadable, review the backup warning
  and explicitly choose to display it. It remains identified as backup.
  A mismatched slot/role or invalid backup is rejected. An unsupported
  primary, unavailable provider or wrong primary identity does **not**
  silently downgrade to an otherwise valid backup.
- Compare a missing snapshot and an unavailable provider; the latter is
  not proof that no snapshot exists. Future world and appearance formats
  have separate hold/default states.
- Change the sample to invalid or future appearance settings. Only the
  separate preview styling defaults; a compatible fictional world
  snapshot remains displayable. A valid appearance record similarly
  does not bypass a held world record.

## Contract and limits

`DemoProvider` is a typed in-memory injection boundary: independent
primary, backup and appearance readings, each with an explicit read status.
The provider snapshots and returns duplicated mock records. The Control
has no fallback to a host. Injecting another source discards the old
preview/loading state. Input is typed GDScript fixture data; it is **not**
a file reader or a general JSON decoder.

Callbacks from detached, hidden or queued-for-deletion controls (including
their ancestors) cannot drive the fixture selection or loading state.
Focus is requested only for an active, visible and enabled in-tree control.

| Domain | Fictional validation |
| --- | --- |
| World | Exact envelope, `orom.j4.fictional-world`, a fixture-only slot, matched primary/backup role and integer version. Version 1 fields are projected into a common version-2 **display** record; version 2 is displayed as-is after validation. Only enumerated fictional locations and bounded integer minutes are accepted. No snapshot is rewritten. |
| Recovery | Requires a validated same-slot, backup-role record and an eligible missing, unreadable or malformed primary. User reviews and explicitly opens it. No actual restore, overwrite, content merge, or backup promotion takes place. |
| Appearance | Separate `orom.j4.fictional-appearance` version-1 packet, only text scale and a preview text contrast flag. Invalid, unavailable or unsupported settings fall back in the sample. They are not used in the world validation gate. |

No functions here replace host authorization or production compatibility
and migration policy. A caller able to execute its own GDScript is not a
trust boundary for this internal projection. A real adapter would need
separately reviewed provenance, version policies, transactional save
semantics, and actual engine/device integration evidence.

## Verification

In the same isolated XDG environment:

    godot --version
    godot --headless --path "tools/jarvis4/$slug" --quit-after 2
    godot --headless --path "tools/jarvis4/$slug" --script "$PWD/tests/jarvis4/$slug/test_native.gd"
    sha256sum -c "docs/evidence/jarvis4/$slug/SHA256SUMS"

Observed **148 checks passed / 0 failed** on exact Godot
`4.8.stable.official.6b1d9928d` headless. The actual native scene,
controls and signals were exercised, including loading labels, explicit
backup, version holds, appearance defaults, and retained native signals
after real detach/reattach, ancestor hide and queued deletion. The expanded
suite independently reproduced the prior focus error and 11 failures
against the earlier isolated commit `8224676b3432af32790e7a1f4c78b574f8753d41`.
See `native-headless-receipt.txt`. The project
targets 4.6-era APIs; no 4.6.3 run, rendered frame, physical device,
stock save, gameplay integration, APK or CI is claimed.
