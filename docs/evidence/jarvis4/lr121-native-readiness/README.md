# LR-121 · Pinned native readiness audit

This offline QA tool checks the exact published **standalone** evidence for
the selected A/B/C native fixtures. It does not launch Godot, import the
game, test a device, or claim any stock integration. Current result:
**local receipts verified; integration readiness blocked**.

## Reproduce

From the repository root, using a local mirror with the approved exact
commits and origin-tracking refs already available:

    slug=lr121-native-readiness
    PYTHONDONTWRITEBYTECODE=1 python3 "tools/jarvis4/$slug/readiness.py" --repo .
    PYTHONDONTWRITEBYTECODE=1 python3 "tools/jarvis4/$slug/readiness.py" --repo . --require-ready
    LR121_EVIDENCE_TEST_REPO="$PWD" PYTHONDONTWRITEBYTECODE=1 python3 "tests/jarvis4/$slug/test_readiness.py" -v
    sha256sum -c "docs/evidence/jarvis4/$slug/SHA256SUMS"

Use `--repo /path/to/approved-local-mirror` if the tool and mirror differ.
Give that path in `LR121_EVIDENCE_TEST_REPO` as well to include the real
local-Git regression in the suite (unit tests can run without it).
Exit 0 means receipt/manifest verification passed, not that integration
is ready. Exit 1 means invalid/missing/moved evidence. With
`--require-ready`, exit 2 means the evidence is internally valid but the
integration gates are still blocked.

The validator rejects unknown or duplicate fixtures and JSON keys. It checks
the exact target version, checked scopes and platforms, every gate, the exact
origin-tracking head, and the corresponding published receipt bytes. It
does not fetch remote objects. A local mirror is not a live GitHub read;
a moved ref needs a deliberate pin/evidence review, not automatic reuse
of old results. `--manifest` does not relax the compiled pin policy.

`--repo` must identify the actual worktree or bare repository root,
not a non-repository or nested path. Git commands discard inherited
`GIT_*` selectors and configuration injections and disable global/system
configuration before applying the offline, no-fetch flags. The selected
local repository and its checked objects still need to be trusted.

## Evidence matrix

| Selected fixture | Published head | Recorded 4.8 headless checks | Exact 4.6.3 isolated target |
| --- | --- | ---: | --- |
| A native touch lifecycle | [f6b0717c](https://github.com/Khayom1/orom-game/commit/f6b0717ca54425ebd024bdd59ce90c47f6944717) | 77 | NOT_RUN |
| B native phone shell | [c2d0dc3a](https://github.com/Khayom1/orom-game/commit/c2d0dc3aa2ea2af69f03277b25e4decfc1ebf4bd) | 84 | REPORTED_ONLY |
| C native workshop/civic | [9f534121](https://github.com/Khayom1/orom-game/commit/9f534121eac32f38bcdfcc1a66f04f44b511f5da) | 114 | NOT_RUN |
| C native save-compatibility lifecycle follow-up | [5dedf341](https://github.com/Khayom1/orom-game/commit/5dedf341a8d7d43a8e717f1ba6ebfe2f28e159bc) | 148 | NOT_RUN |

The reference binary string recorded by these four receipts is
`4.8.stable.official.6b1d9928d`. A 4.6 API compatibility aim is not an
engine run. B has a separate author-only Linux headless capture at exact
`4.6.3.stable.official.7d41c59c4`, 84 checks and exit 0, documented in
`LIVE_REQUESTS.md` snapshot blob
`2b916bd8cf91d8feb2484433fe27eb35695bf916` under the first native slices
publication. That author report is not in the B commit's pinned README,
and this offline audit does not load or independently verify the inbox
snapshot. The report lists the archive digest, not a binary digest.
Accordingly it does **not** close the independent target headless gate.

The output separates four open gates. Exact target-engine headless
evidence is unverified across the selected heads; graphical rendering
is NOT_RUN; physical Galaxy A35 is NOT_RUN; an actual stock cross-bundle
run is NOT_RUN. Neither headless checks nor screenshots would substitute
for stock-game authority or device lifecycle verification. No APK, build,
performance, screen-reader, or production claim follows.

J4-007 supplies the exact-subject, explicit evidence-status, and
fail-closed schema philosophy. This follow-up does not duplicate its
generic parent/path auditor. It applies four narrowly reviewed native
receipt pins, strict engine/platform scope gates and a shared blocker
report. New candidate heads or future device/integration claims require
separately reviewed evidence and a policy update.

## Verification

Fifteen regression tests passed under normal and optimized Python 3.12.16
with the approved local mirror. The old published `cd9a622e` accepted a
non-repository path with an inherited `GIT_DIR` pointing at the mirror.
The corrected version rejects it with exit 1 and no verdict stdout;
the approved mirror produces byte-identical JSON even with conflicting
inherited Git selectors and config keys.
The real CLI read four exact local Git refs and receipt blobs. It returned
exit 0 with `VERIFIED_LOCAL_RECEIPTS / BLOCKED`, and exit 2 when readiness
was required. See `audit-receipt.txt` for the deterministic report digest.
