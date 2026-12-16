# LR-118 B / LR-124 · independent cross-civic v1.1 redaction review

**Detached display projection confirmed; no live authority or installation.** The frozen v1.1 author replay matched in both isolated modes (6,610 retained author assertions and 1,296 prior peer comparisons). This independent review adds **28 vectors / 144 named checks**, including the six previously documented fictional caller-label echoes and separately chosen neutral, boundary, malformed, and held cases.

The source difference is one exact 26-byte deletion from Decision.as_record: the caller label at fixture_scope.name. The previous version echoed each valid synthetic label once; v1.1 emits none. The two serialized outputs match exactly after removing this field from the old output. The caller object and label remain internal for scope validation. This result concerns records from arbitrate followed by as_record, not generic serialization of an internal Decision or a live integration.

The bounded output shape, exact source classifications and all 16 strictly false effect flags are unchanged. Same-value cloned scopes, wrong phase, malformed or wrong provenance, duplicated kinds, invalid label grammar and changed terminal evidence retain the appropriate blank held stage. Independent boundary cases keep separate school/clinic/help reference-window labels, with no aggregated open state or invented clinic closure. Existing fixed public source identifiers and schema/axis facts remain part of the inert record; no caller-provided place label, private identity, upstream staffing/attendance detail, routing, service or rights is added. These labels and equal fixture stamps do not establish live freshness, real people, present staff or authorization.

Use the exact sealed directories in the same shared source environment:

~~~sh
set -e -o pipefail
for m in -IB -IOB; do
  (cd "$NEW_AUTHOR"; sha256sum -c SHA256SUMS; \
     python3 "$m" replay_redaction.py --shared "$SHARED" | cmp - source-replay.json)
  python3 "$m" "$PEER/review_redaction.py" \
    --author "$NEW_AUTHOR" --shared "$SHARED" | cmp - "$PEER/independent-replay.json"
done
~~~

All original inventories rehashed after the review. No J4, actual UI, stock, native execution, source deployment, health workflow, external destination, payment or real record was touched.

