# Independent LR-117 v1.1 synthetic-only review

**Accept the three synthetic policy corrections; hold property promotion and all runtime use.** The unchanged exact source still has 159 fictional residents, 84 adult eligibility statuses unknown and 75 under-18 ineligible by the OROM rule. The six transport/minibus occupations, three historical private stock claims and four original stock placements confer no resident driving permission and establish no current taxi or minibus service. The 17 pool IDs and 21 across historical visits are not a current fleet or rights. SC-001 still joins an 11-home property pin to an earlier roster, while the later roster has 12; `household_p023` is the concrete drift. Nothing was repinned.

## Independently verified

- Candidate byte closure: 7 files registered by the v1.1 manifest, the manifest itself and its exact SHA256SUMS wrapper. The prior author and independent peer hashes stay unchanged. Both standard and optimized interpreter modes reproduce the candidate's complete author evidence (52 carried test bodies, 69 new, 1,395 interval cases and 360 ID checks), including the unchanged exact held source audit.
- The peer independently constructed 475 fresh model evaluations and 500 structural input refusals. It reproduced the prior false positives directly on v1 and refused the same underlying short-grant/routine/identity cases on v1.1. A matching false or unknown during any overlapping minute vetoes an otherwise full valid grant in six ownership/use modes; exact adjacency is not overlap. Different actor, vehicle, endpoints, mode or *known other issuer* records do not veto; the same ID string in a different typed table does not authorize.
- Alternative motions require an independently confirmed compatible routine, purpose, endpoints and witness. Actual fallback windows, not failed driving times, control conflicts. A true drive is never removed in favor of an overlapping fallback. Adjacent permitted intervals may coexist. A rejected drive is still rejected if a separately witnessed passenger option is suggested; no movement or scheduling is performed.
- The synthetic prefix is checked across every entity/reference field, including nested owner and issuer IDs, with valid lower-case maximum length still accepted. Bare stock IDs and ambiguous lookalikes fail CLI without dispositions. A synthetically prefixed identifier is not a stock alias or a real account.

## Bounded input-validation note

The constructor validates the spelling and type tag of an issuer, but does not verify that **every historical/unrelated grant** issuer resolves to an entity in the modeled registry. An otherwise well-formed, namespaced unregistered issuer is ignored on comparison with the actual modeled holder. Tested separately for individual, household, pool and service: a foreign denial does not veto a valid owner grant, and a foreign affirmative by itself remains HOLD. There is no new scope capability or route/service grant. If a future consumer treats the contract as full input-integrity validation, reject dangling issuer references explicitly or surface inert validation diagnostics; this is not a reason to undo the fixed permission interval policy. Current code never uses the suggestions as authority and a live bridge is absent.

## Reproduce

Run from the review directory using the immutable staged author/previous/previous-peer folders. The successor author test is sequentially replayed in the same mode as the independent script. No game, native or private-save access is involved.

~~~sh
set -o pipefail
python3 -IB review_successor.py \
  --author "$V11_AUTHOR" --original "$V1_AUTHOR" --old-peer "$V1_PEER" \
  | cmp - independent-result.json
~~~

Repeat with `-IOB`. The independent result includes the exact inputs, named checks, counts and digest of the fresh fixture outcomes. Registry namespaces and simulated times are a policy model, not physical behavior, actual ownership, passenger reservation, service, license or dispatch proof.
