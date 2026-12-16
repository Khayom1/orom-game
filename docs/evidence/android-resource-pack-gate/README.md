# Offline Android resource-pack gate

## Why this gate exists

The first local Godot export in [review PR #41](https://github.com/Khayom1/orom-game/pull/41)
returned exit 0 but included 19 ignored `build/` outputs. The separate exact
checkout, `build/.gdignore`, external HOME/cache/output and normalized profiler
path removed those entries. The clean unsigned rehearsal reported 819 unique
nonempty members, 108,518,564 bytes and whole ZIP SHA-256
`c0e2fcd0e6e706172ad7f2c58a4650ccdc0cf52f9370a87a519c765034375e63`.
This is provenance for the gate's format, not a claim that this tool has
rechecked that ZIP. No package contents or signed artifact were redistributed.

This gate reads a standalone Godot Android resource **ZIP**, not an APK, AAB,
PCK, signer or delivery artifact. Its profile is deliberately limited to stock
OROM resource outputs: `project.binary`, the notices, Godot import/export
products and caches, the game bytecode/remaps, shaders and the documented asset
families. The exact trusted member manifest narrows this profile for each pack.
Godot's [4.6.3 resource ZIP writer](https://github.com/godotengine/godot/blob/4.6.3-stable/editor/export/editor_export_platform.cpp#L376-L396)
uses classic deflate, no per-member extra fields or comments and
[closes the ZIP without a comment](https://github.com/godotengine/godot/blob/4.6.3-stable/editor/export/editor_export_platform.cpp#L2064-L2076).
The UID cache can contain inert `res://qa/` references; QA files cannot be
archive members, and QA HOME/build markers there still fail.

## Trust and use

The release reviewer must get the manifest digest and pinned commit and tree
from a **separate authenticated, independently reviewed** export record. Never
generate or bless the expected manifest from the untrusted ZIP being checked,
and do not accept pins supplied only alongside it. The gate binds archive and
member bytes to those pins; it does not attest the exporter's identity or learn
what files actually came from Git. The pack and trusted inputs should remain
immutable and under reviewer control through later delivery steps.

Required UTF-8 manifest object (the placeholders below are not valid pins or a
complete member inventory):

```json
{
  "profile": "orom-godot-android-resources-v1",
  "source_commit": "<reviewed Git SHA-1>",
  "source_tree": "<reviewed Git tree SHA-1>",
  "archive_sha256": "<independent whole archive digest>",
  "archive_size": 108518564,
  "members": [
    {
      "path": "project.binary",
      "size": 1200,
      "sha256": "<independently verified member digest>"
    }
  ]
}
```

Run from Linux/POSIX with Python 3.12 (tested) and no network:

```sh
python3 -B tools/check_android_resource_pack.py \
  --pack "$PACK_ZIP" --manifest "$REVIEWED_MANIFEST" \
  --manifest-sha256 "$REVIEWED_MANIFEST_SHA256" \
  --source-commit "$REVIEWED_COMMIT" --source-tree "$REVIEWED_TREE"
python3 -B -m unittest discover -s tests -p 'test_android_resource_pack.py'
```

Exit 0 prints only aggregate verified facts: source/tree pins, archive SHA,
byte and member counts. Exit 1 reports a fixed rejection code and does not
extract, run, print or send archive payloads or member names. Invalid CLI
arguments return 2 without echoing supplied values.

## Policy and bounds

A member has one canonical ASCII relative path, no traversal, slash aliases,
case-fold collisions (including directory prefixes), file-vs-directory overlap,
directory marker, symlink or device. Ignored QA/build/local/home/cache/debug
outputs cannot become trusted just by listing them in a manifest. A second
scan rejects known QA and local-path markers in bounded control metadata,
including escaped JSON strings; it is not a general PII or secret scanner.
No ZIP64, split, encrypted, wrapped, padded, commented, unknown-method or
ambiguous local/central archive structures. Each member's stored/raw-deflate
stream must consume exactly its declared bytes and agree in size, CRC and
cryptographic SHA. Independent SHA pins are required at both manifest and ZIP
boundaries. The same open archive is rehashed after verification.

The gate bounds the compressed ZIP (512 MiB), manifest and central directory
(4 MiB each, before ZIP parsing), entries (4,096), expanded total (768 MiB),
individual member (96 MiB) and retained control metadata (2 MiB per member).
Strict format rejection is intentional; any revised export profile must be
reviewed, not passed by weakening the gate or generating a matching list from
an untrusted ZIP.

## Evidence and remaining gate

- Base verified: [PR #41 commit 1b0cf1f7](https://github.com/Khayom1/orom-game/commit/1b0cf1f72ecc85d584c7ae139f794431363768fb),
  tree `898c48f47d89bcec13a7e6067e4d969ba4719f2e`.
- Python 3.12.16: **21/21** tests, 0 failures. With cloud storage emergency
  read-only, the exact source and test module were compiled from text and
  executed through a `python3 -B` in-memory harness, with synthetic BytesIO
  ZIPs and a mocked CLI I/O failure. This ran the same unittest bodies and made
  no new files, isolated export, Godot run, CI or paid request.
- Tests cover matching classic/descriptor/stored ZIPs, required runtime,
  pins, wrong inventory/size/digest, read limits, traversal and collisions,
  ignored test/HOME entries, symlink and extra metadata, wrapped archives,
  local headers, corrupted CRC, deflate integrity, decoded metadata markers
  and redacted CLI failures. They do not contain user data or a signed APK.
- Next: on a writable clean checkout, obtain the exact independently pinned
  manifest and full unsigned export, run this gate on both the clean pack and
  a harmless seeded ignored-worktree fixture, and review any actual format
  restriction discovered. No direct #41 archive rerun, workflow/export preset
  change, APK/signature validation, release or physical-device claim.
