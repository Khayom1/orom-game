# Source16 recovery preview publication

This is a separate recovery-controller function. It never builds the game,
edits the owner inbox, grants visual acceptance or changes the source16 APK.

The technical collector and supplemental profile run with read-only repository
permissions. Their bounded PREVIEW_MANIFEST.json files are SHA-256-bound through
the recovery job outputs. A later minimal publisher job receives contents:write
only to publish actual preview bytes to the hardcoded
recovery/orom-16-delivery branch under verification/source16/technical and
verification/source16/profile.

GITHUB_TOKEN contents:write is repository-wide, not a branch-scoped credential.
The implementation therefore hardcodes the repository/ref/path, checks expected
HEAD before and after creating Git objects, and uses force:false for the update.
It never forwards Authorization to a redirect and never stores the token.

Before upload it verifies exact source/run/controller/recovery identity, pending
review state, safe paths, file counts, byte limits, every original hash/size,
complete file membership and provider member identity for original screenshots.
Technical images come from original run49544759209; profile images are a new
independent reproduction and are explicitly a separate scope. No resize or
re-encoding occurs. The image content is not artistically approved by this tool.

The publisher does not open a new PR: the existing unfiltered pull_request
trigger would start a redundant full Android/soak workflow. Only its recovery
branch is updated, and the recovery workflow excludes the preview/review paths.

Thirteen adversarial unit test methods were authored in this checkpoint but
have NOT run: the local executor remains offline. The dedicated supported
recovery workflow must run them before publication. Failure/race tests check
that a pre-existing/racing branch is not overwritten and that source/run/hash,
traversal, hidden/private paths, extra members and synthetic acceptance are
rejected.

After a reviewer opens the actual exact-source images, their observations may
be written in a separate attributed visual-inspection.json. Missing listening
or physical-device tests remain pending. That later record does not rewrite
the original artifacts or pretend it existed when technical assembly occurred.
