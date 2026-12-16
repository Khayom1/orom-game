# LR-113-A · v1.1 independent swim ownership review

**Portable corrections confirmed. No native or integration acceptance.** The sealed v1.1 author replay (8,728 counted controls, 488 nominal membership points) matched in both modes. The original v1 author and 279-control v1 peer inventories remained exact. This peer adds **169 named checks** on pinned #90 source objects, exact detached GDScript fragments, and a small independent set of fixtures.

- Player's stock 48° / .29 m and NPC's 45° / .30 m facts remain separate. The corrected policy accepts each canonical equal-angle vector and rejects just beyond it. Signed/off-axis fixtures whose raw Y gives the opposite answer verify the normalization step. A 46° fixture is Player-eligible and NPC-ineligible. Both retain the .29 m horizontal fixture cap; this is not a claim about the actual NPC clearance or floor contact.
- The binary32 **component-storage-only** contrast changed one of eight portable outputs: the nominal 45° NPC case becomes false when only its components are rounded before the existing Python projection. A real Godot build can round intermediate operations differently. This is not a native reproduction, and exact native equality remains held; no tolerance adjustment is authorized by this observation.
- Re-tagging both current rows as the other role while retaining history now fails. Nonzero startup without history needs the separate exact scoped marker, and a marker cannot coexist with continuation history. The deliberately repeatable same detached marker still gives identical advice; it is not producer, replay or epoch authentication. Foreign water/sole role cases, malformed starts, and all runtime flags were tested.
- The pitched historic Player floor-flag case still differs from stock NPC; a scoped unproven tilted sole does not overwrite the transported bed. The shifted eight-point shore path again yields one entry and one exit. Historical reports and authored water membership remain separate from current support. There is still no authored deck at the synthetic upper creek deck sample.

Both modes reproduce with only the already staged exact-source directories and public #90 bare objects. The author verifier requires its pre-staged portable grammar; the peer only translates bounded source fragments and never starts an engine.

~~~sh
set -e -o pipefail
for f in -IB -IOB; do
  (cd "$NEW_AUTHOR"; sha256sum -c SHA256SUMS; python3 "$f" verify_swim_ownership.py | cmp - source-replay.json)
  python3 "$f" "$NEW_PEER/review_swim_v11.py" --author "$NEW_AUTHOR" --prior-author "$V1_AUTHOR" \
    --prior-peer "$V1_PEER" --stock-git "$EXACT_90_BARE" | cmp - "$NEW_PEER/independent-replay.json"
done
~~~

