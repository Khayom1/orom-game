# LR-118 · Суман clinic v1.2 standing envelope

**One detached source correction, no clinic mounting or real action.** This cut leaves all v1.1 bookend, stamp, row, queue, expiry, clock, service, referral and authority rules unchanged. The author and independent v1.1 freezes remain intact. The same alternative static location is context only; original p022 and overlapping Continue remain held.

In the original stock [NPC code](https://github.com/Khayom1/orom-game/blob/b4b69a392ca76e466fcdce5cdce02d6bed38a5a1/game/npc.gd#L61-L80), the standing resident capsule is **.30 m radius and 1.70 m height**, with a feet-origin body. The separate [rural startup clearance probe](https://github.com/Khayom1/orom-game/blob/b4b69a392ca76e466fcdce5cdce02d6bed38a5a1/game/rural_residents.gd#L86-L92) is **.29 m / 1.65 m**. The latter is preserved as source description, not used to judge overlapping standing-role claims.

For two reported standing fixture bodies, the existing conservative predicate now uses the larger nominal envelope: both horizontal separation strictly below .60 m and vertical separation strictly below 1.70 m are required for the overlap refusal. Exact touching on either axis does not prove overlap or clearance. This is a conservative horizontal/vertical envelope test, not a full capsule intersection, registered body, real observation or a walk check. Both previous inert examples (.59 m horizontal; 1.66 m vertical) now hold. Nonoverlapping labels remain unbound original-roster proposals; they do not create a mapped receiving service, staff assignment, room, bed, opening, real access, repair or medical offer.

## Reproduce

Use the sealed v1.1 and its independent peer, the original v1 author/peer used for predecessor replay, exact previously corroborated static survey JSON, and exact local #90 Git objects. Neither native engine, game world, actor, actual service, profile, user save, publishing, APK, CI nor stock source is touched. The comparison includes the original v1.1 1,690-check author and 170-check peer receipts, strict edge checks, an independent 162-case geometric matrix, the original bookend/row controls executed against the new cut, and all 1,440 logical minutes compared when no competing bodies are reported.

```sh
set -o pipefail
python3 -IB verify_clinic_v12.py \
  --v11 "$V11_AUTHOR" --peer "$V11_PEER" \
  --v1 "$V1_AUTHOR" --v1-peer "$V1_PEER" \
  --geometry "$ORIGINAL_ALT_GEOMETRY" --stock-git "$EXACT_90_BARE" \
  | cmp - source-replay.json
```

Repeat with `-IOB`. This is an author-side source check, not a new independent review or any permission to mount, staff, admit, quote or offer care.
