# Independent condition-envelope source review

Verified the exact LR-119 condition parent, tree, blob and bytes against Git.
A pinned condition state advanced two synthetic vehicles. The only untouched
record was byte-identical; order preserved case-distinct IDs. Nine negative
cases rejected partial edits, duplicate or swapped identity, invalid order,
stale replacement digest against a re-tagged current envelope, other datasets,
and unknown format revisions. The original input bytes were unchanged after
each refusal. A repeat against the same immutable source remains deterministic;
this is not a persisted CAS implementation.

The initial envelope implementation returned a safe status but its buffered
256-byte probe touched an artificial native-body sentinel. The correction
was rechecked at the descriptor boundary: exact OROMWORLD2 layout rejects
on one **unbuffered ten-byte** read, including when passed as the public CLI's
pinned condition-module argument. Partial first reads and a whitespace/BOM
prefix independently held without reading the synthetic body. The no-follow
open flag was observed on Linux. Native source layout was read from the
exact baseline **source code**, not from any checkpoint. No real save was
opened or decoded during either review.

From a condition-envelope branch checkout, using a local git directory with
the pinned commits and Linux Python:

```sh
s=j3-122-condition-envelope
p="docs/evidence/jarvis3/$s/peer/adversarial_review.py"
m="prototypes/jarvis3/$s/condition_envelope.py"
python -B "$p" --git-dir "$GIT_DIR_WITH_PINS" --envelope-source "$m"
python -BO "$p" --git-dir "$GIT_DIR_WITH_PINS" --envelope-source "$m"
```

The independent receipt matched in both modes. This does not exercise game
persistence, production files, Godot runtime, rights, or physical devices.
