# LR130 independent original adult workwear acceptance (bounded)

This is an independent peer check, not a clothing author or an engine importer.
The exact source is Fleet's adult v1.1, not a generic adult/youth body. The
isolated Continue author archive remains unchanged. Both exact author modes
were run (1,202 checks); the independent runner regenerates 3,545 controls in
each corresponding mode, checking geometry/accessor bytes and remeasuring actual
rest-skinned vertices.

- The wardrobe is real geometry: 74,580-byte standalone GLB, 1,164 vertices,
  2,010 triangles, 37 opaque per-vertex colors, one indexed primitive, no
  texture. The fitted preview replaces eight upper-clothing primitives with
  that exact one, without overlaying the jacket. The other 15 (hair, face/eyes,
  skin, trousers and shoes) are byte-equal including every referenced
  accessor, triangle index, weights and material; 21 joint references, inverse
  bind bytes, and eight nonskin anchor identities, parents and world rest
  coordinates are unchanged. Dressed GLB is 354,032 vs 402,512 bytes (48,480
  / 12.044361% smaller in this comparison); 16 vs 23 drawing primitives is a
  file fact, not a runtime draw-call or FPS result. It retains 1.7855 m body
  height; no animation clip is embedded.
- Separately traced the actual skinned neck and cuffs against sectioned mesh.
  Six neck slices × 48 rays yielded 288 usable pairs; minimum observed gap
  4.84558 mm. Four sections of each wrist: 50 paired / 142 unmatched per wrist;
  minimum pair gaps 2.55374 mm left and 2.54753 mm right. Matched outer radii had
  no negative gap. Unmatched rays and the rest of the garment are explicitly
  unproven. A radial pair is not a pointwise cloth collision check.
- Viewed exact three authored Blender 4.3.2 Cycles CPU stills (hashes and
  dimensions in the receipt). In front and three-quarter, a distinct olive
  V-vest, five front fasteners and offset utility pockets show over an oatmeal
  shirt; the former jacket is not visible. The neck/collar line is distinct
  and no conspicuous upper-garment tear shows in the modest upper-body pose.
  Wrist ends are partly out of shot; material is stylized, not fabric simulated.
  Pose image is one small Blender Euler probe and is not equivalent to the
  author's separately measured glTF CPU pose passes. No engine/re-render,
  motion quality, arbitrary cloth fit, other actor/age or replacement policy,
  Android/A35, save/stock install, publication or integration is certified.

Recheck braced outside the authored inputs:

    set -euo pipefail
    sha256sum -c SHA256SUMS
    for mode in -IB -IOB; do
      python3 "$mode" verify_vest_peer.py | cmp - independent-replay.json
    done
