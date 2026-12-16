# OROM local native runner

Run different assignments from their own authorized Git worktrees. Use
the full assigned commit, not a moving branch name. Python and source
staging can run in parallel; Godot itself shares one cooperative lease
on the existing Linux cloud computer. This does not add model slots or
connect a second account.

Requires Linux, Python 3.12+, Git and an already-installed Godot
4.6.3.stable.official.7d41c59c4. No remote fetch, SDK or signing key.

~~~sh
python3 -B tools/orom_native_runner.py \
  --worktree "$WORKTREE" --head "$EXACT_SHA" --godot "$GODOT" \
  --smoke
~~~

Select exactly one mode: --version-only, --import-only, --smoke, or
--qa qa/NAME.gd. The origin must be canonical Khayom1/orom-game and
the actual HEAD must match. Uncommitted edits are never run. For an
authorized pending patch, commit just your scoped files on your own
branch and pass that SHA. The runner does not modify the checkout,
branch or Git config.

Each run prints a private artifact dir. It contains receipt.json,
phase logs, private HOME/XDG/TMP, and a Git archive snapshot with
its own import cache and private project/build output. The wrapper
validates exact archived bytes against Git blobs; it rejects links,
omissions, modified archive contents, conflicting output directories
and inherited caches. Existing Main smoke must produce a positive
project/build/gameplay.json; a green process exit alone is insufficient.
Do not package an APK from this private snapshot.

## Prepared binary assets

Some licensed stage inputs are intentionally absent from Git. Use a
complete, already reviewed local cache from the authorized asset
pipeline. Append --assets-from "$PREPARED_PROJECT_ROOT",
--asset-manifest "$MANIFEST_JSON" and --asset-sha256 "$REVIEWED_SHA256".
The JSON object has version: 1 and a files array. Each row contains
path (e.g. assets/visual/lighting.hdr), bytes (positive integer), and
sha256 (full lowercase digest). Verify the approved manifest's SHA
separately before running it.

The runner copies only entries with exact hashes and known licensed
visual/character/wildlife/audio paths. It cannot overwrite committed
files and will not copy home data, arbitrary QA, remaps, import caches,
settlement bakes, secrets or signing records. The receipt separates
the supplied asset SHA/count/bytes from committed source identity.
A hash match is not proof of a license; keep the original pipeline
provenance separately. Do not share the local cache across profiles.

## Local limits and cleanup

The shared lock is /tmp/orom-native-runner-v1-<uid>/engine.lock. It is
per UID and computer, not a cross-account service. Never delete it to
obtain a slot. Callers that bypass the wrapper still need the team
queue. The guardian watches its parent pipe and kills the owned
process group on parent loss or deadline. A script error is recorded
and stops a hung group without waiting for the timeout. If a host
kills the entire environment, an interrupted receipt might still
say running; that is not a pass. The wrapper is not a sandbox for
untrusted commits or programs deliberately escaping their group.

Default budget: 150 wall seconds after Git preflight, including
staging and lease wait; override 1–300 seconds. Up to two allowed CPUs
per subprocess by default (1–4). Memory 6 GiB per process, source
archive 512 MiB / 40,000 Git blobs, assets 256 MiB / 1,024 entries,
native file output 128 MiB per file. These are not aggregate memory
or disk quotas. Snapshots use disk on each run; don't automatically
delete other workers' data.

~~~sh
python3 -B -m unittest discover -s tools/tests -p 'test_orom_native_runner.py' -v
~~~

The automated fixture suite uses a fake binary and a private lease.
It covers competing calls, independent worktree state, timeout and
caller SIGKILL/child cleanup, refusal of incorrect commit/origin/engine,
asset isolation, export omissions, positive Main report and errors
with zero exit or a hang. These are not a Godot build or device test.

References: [Godot 4.6 CLI](https://docs.godotengine.org/en/4.6/tutorials/editor/command_line_tutorial.html),
[Linux flock semantics](https://man7.org/linux/man-pages/man2/flock.2.html),
[Python 3.12 archive filters](https://docs.python.org/3.12/library/tarfile.html#tarfile.data_filter).

## Verified cold evidence

- Runner implementation `4cd21ad0b1490421798ddab1fdaf8bf0f233b960`: 12/12 local fixture tests
  passed after restoring the coding environment.
- Exact #30 source `e9421b6f6cc0d0ed65f31fcba5396abb15728cd9`, tree
  `f0e317910c82972a7c2c1599293429e0090aa631`: 803 Git blobs / 23,499,796 bytes.
  The tracked checkout stayed clean, with no `.godot` or `build` added.
- Read-only prepared inputs: 91 approved files / 125,124,868 bytes,
  manifest SHA-256 `69f6b1e0a21d03c5d3d8cb9a507e41866fa2ff16904fc4f43081c7d771cf3851`.
- Official Linux `4.6.3.stable.official.7d41c59c4` engine,
  binary SHA-256 `f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3`.
  Engine version, cold editor import, and Main smoke all exited 0.
- Main reported `OROM_SMOKE_OK`: 1.723 m of actual
  input-driven movement, 3 ripples, 2 stone skips, 6 authored humans and
  7 birds in this fixture. Test-log SHA-256
  `0f38a2e4b3487f38ae0e004e933420d1567b5f234b4660feca3bbcbe97ebb521`;
  positive private gameplay report SHA-256
  `d8ce2fba278e02778be5101b646953a45182ec3a2342f23afba6c4bea861a305`.
  The runner-generated `.gdignore` kept its report folder out of import.
- Earlier local attempts intentionally remain failures: no licensed
  inputs, then no private report folder. The restored draft addressed
  both and ran from a cold snapshot. This headless gate is not a GPU,
  audio listening, signed APK, A35 or broad release acceptance test.
