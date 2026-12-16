# J4-007: portable evidence receipt verification

Actual example uses the published J4-003 ref and the checks reported for that standalone package. The tool checks the receipt data contract, exact fetched origin ref, direct parent and full additive changed-path set; it cannot prove a claimed test ran or independently verify APK, runtime, or physical device. Those fields must remain `not_run` in portable receipts. No parallel asset hash validator, runtime changes or external dependencies.

Fetch `git fetch origin refs/heads/jarvis4/j4-003-accessible-icons:refs/remotes/origin/jarvis4/j4-003-accessible-icons` in a repository containing the exact history, then run `python3 tools/jarvis4/j4-007-evidence-receipt/receipt.py docs/evidence/jarvis4/j4-007-evidence-receipt/published-icons.json --repo .` and `PYTHONDONTWRITEBYTECODE=1 python3 tests/jarvis4/j4-007-evidence-receipt/test_receipt.py -v`. Original OROM tooling.
