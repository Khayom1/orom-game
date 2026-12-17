# OROM: distinct mobile characters for 40 families

Detached character art and validation. No gameplay, APK, or production assets are changed by this directory. The owner’s reference images are not redistributed or projected onto meshes.

## Population source

`roster/roster.json` identifies the 159 fictional art slots in the existing 40 households: 71 adults, 13 elders, 30 adolescents and 45 children. These counts refer to source identities, not completed assets or live actors. The opaque slot IDs refer only to the exact pinned source order; they are not replacements for existing game entity IDs. Age bands and kinship edges come from the source, while presentation and appearance are art decisions.

To verify the list from the original public roster:

```sh
set -o pipefail
curl --fail --silent --show-error --location https://raw.githubusercontent.com/Khayom1/orom-game/a627ebdb6170a6ca4a9e1199e1f8f0f4a6353f1e/assets/population/roster.v1.json |
  python3 roster/derive_roster.py --check roster/roster.json
```

## Acceptance

First establish a clothed, rigged, textured and distinct exemplar against the near-photographic reference, not merely against the previously rejected stylized model. Inspect the same exported asset in front, three-quarter and profile close-ups, and check lighting and movement. Shape and proportions must differ without relying on hair, outfit, and color alone. Count an identity only when its actual asset passes review. Do not scale an art method that still misses the close-up bar.

Set near, mid and far budgets separately. Share eligible materials, rigs and wearables without making faces identical. Measure packed bytes, runtime resources and Android frame/memory behavior separately. Detached import, desktop rendering and reduced transport bytes are not Android acceptance.

[Existing R7E benchmark](https://github.com/Khayom1/orom-game/blob/c26db136f8decf2b9039eac2a8d1c156590ab790/prototypes/jarvis4/npc-family-compact-baseline/review-assets/rustam-r7e/README.md) is a preserved, independent comparison. Its owner acceptance remains held. It is not copied into this lane, is not the new first candidate and is not counted as new work.

## Tools and evidence

- [Four age-band benchmark briefs](roster/art-age-brief.json): original design requirements for specific fictional slots, not model inventory.
- [Distinct geometry](IDENTITY.md): authoring coefficients, exported-face duplicate checks and documented probe data.
- [Mobile audit and motion](tools/MOBILE.md): measured per-asset budgets and authored idle/walk. A detached stock fixture exposed a swing/ground-correction mismatch; stock remains unchanged.
- [Texture transport](transport/README.md): measured 32.11% smaller transfer archive for two revisions of **one** character, restored byte for byte. Not an APK or phone-memory saving.
- [Acceptance checker](review/README.md): enforces linked visual, comparison and physical device evidence; it does not issue aesthetic approval.
- [Frozen F01M01 review files](review-only/F01M01/): one real modeled and animated actor in near and world detail levels, held for visual and stock gameplay reasons.
- [Detached Godot runner](godot-review/): pinned source checkout fixture; engine import and motion are separate from rendered and physical-device validation.
- [Reproducible art producer](producer/): fitted and rigged character, two meshes and animations, five checksummed CC0 source packs and export validation.
