# LR-113-D / LR-122 distant activity cadence: independent source review

**Conclusion: portable equivalence in the intended pure far-chooser reading scope; native and integration HOLD.** The immutable author's 62 named checks, 240,240 choice outcomes, 288 pre-route cadence cases and 11 same-timestamp changes were byte-identical to the author result in both isolated Python modes. The peer adds 234 named results and its own full-service shape oracle; it reuses the pinned, bounded author translator only to execute exact fragments as portable models.

## Boundary that matters

Stock's public service inquiry scans the entire staffing roster and returns separate schedule, staff IDs, capacity, stock, hours and reason fields. Open, staffed, and out of stock can coexist. Closed and staffed can also coexist. The proposed distant query answers only whether the actor may choose a bakery visit; it must **not** replace public service, near selection, delivery, or the later stock activity/inventory mutation. In the authored records, Rustam and Mavluda use distinct staff and assistant anchors. The census is intentionally a site/job/work/arrived/mapped-goal/<0.65 m 3D check, not a new person-identity or trip flag policy. Stock writes that clear trip goal and arrival are distinct from this Boolean.

The peer compared boundary-adjacent opening and closing, zero/negative stock, absent workers, distinct village roles, both staff results across signed axes and actual diagonal 3D offsets, and contiguous decision boundaries. The pure chooser's same-call gap runs only primitive reads/conversions and a read-only schedule; the public census mutates only its own output list/flag. Per-call freshness is necessary: the unchanged stock step can consume/replenish stock between decisions. The designed optimization does **not** promise equivalence for arbitrary effectful producers or malformed dictionaries. A synthetic substitute for a Vector3 distance read changed its own second answer: stock did two probes and chose shop, while the narrowed path performed only one and chose walk under that *out-of-contract* input. A separate deliberately incomplete capacity field demonstrates another such boundary. These are portable proxies, not examples of current stock behavior, an external exploit, or a newly wired feature.

## Counted work

In the exact author grid the old path made 12,984 full inquiries; the narrowed path made 11,740 Boolean inquiries. It avoids 1,244 same-call failed duplicate inquiries, with another 9,024 calls stopped before roster materialization by hour/stock. The candidate materializes 32,592 references even though it visits only 14,972 records, versus 155,808 for both categories before. Closed/empty fixtures do no candidate roster copy; open/unstaffed still copies and checks all 12 once. The first-ready fixture still copies 12 references even though it examines a single row. The peer includes both failed and successful costs, tracks distance and schedule work separately, and does not sum heterogeneous counters into a CPU estimate. Native typechecking, engine floating/vector representation, full decision integration, runtime work counts, FPS, actual orders, and Galaxy measurements remain unverified. No caller is mounted.

## Reproduce without a native process

Use the exact frozen author and prior route roots, read-only public #90 bare Git object store and pinned standalone grammar, not a game workspace or player records. After setting the five shell variables, compare both isolated Python modes to exact receipts. This folder contains only portable peer evidence.

~~~sh
set -e -o pipefail
for flags in -IB -IOB; do
  (
    cd "$FAR_AUTHOR"
    python3 "$flags" qa/compare_far_activity.py \
      --stock-git "$EXACT_90_BARE" --parser-dir "$GDTOOLKIT" --prior-route "$FROZEN_ROUTE_SOURCE" \
      | cmp - source-replay.json
  )
  python3 "$flags" "$PEER/review_far_activity.py" \
    --author "$FAR_AUTHOR" --git "$EXACT_90_BARE" --route "$FROZEN_ROUTE_SOURCE" \
    | cmp - "$PEER/independent-replay.json"
done
~~~

