# LR-049 · Bind p023 only after real housing was verified

This data-only follow-up is based on [PR #63](https://github.com/Khayom1/orom-game/pull/63) exact `2633f814ec88127775fd2a856e8a5fa15f54464a`. Only one binding changes: the existing fictional Bogiston household `household_p023` gets `bog_infill_03`. Every member ID, role, age, relationship, other household and p021/p022 live stream table remains untouched. No `game/`, `qa/`, save, ownership inventory, shelter, terrain, bakes, or runtime files change in this follow-up. In particular, this does not spawn any p023 person or animal, promise campsite operations, allocate livestock, schedule farming or prove all 12 real livestock homes.

The validator reads typed literal home definitions from its two explicit reviewed infill paths and does not execute them. A known family cannot omit its verified home link and falsely revert to an unplaced status. Wrong homes (including another family's valid existing home and a phantom derived ID), or an unavailable authoritative home, are refused. Strict aggregate mode continues to refuse unplaced families. The offline pilot remains exactly ten authored IDs from p021/p022 with a runtime maximum of four and zero p023 IDs in its projected output.

| Independent evidence | Exact result on unlinked parent prior to this data-only step |
| --- | --- |
| p023 real roof, three bed supports, hall, contextual sit/stand and physically traversed yard from old road | Godot Main 12/12; log SHA-256 `3af541d10ebb577f48cb74a4a174f7fbd5652fb0750c1d48ca54b194df1ecd61` |
| No original houses, room access, seats, exits or save/state changed | Unmodified p021/p022 native 20/20; log SHA-256 `914c936f270eb815f8a0146a7f4c29db69ce715cb7a01665950db48615a1f54a` |
| Existing pilot still worked and all original profiles stayed | Unmodified p021/p022 native 13/13; log SHA-256 `bf0464c1df02ced738946f319c7c344a5890df5891d1c6bda96173e8ef0080b5` |

One home was added to the real source-backed roster: **12 of 40 households / 50 authored identities linked; 28 households / 109 identities unplaced; 18 original residents preserved byte-for-byte**. Authored identities are not active-body counts. The rear yard reserved at #63 is not a shelter. Wider NPC, livestock, physically tested phone, verified LAN and authorized release remain separate.

```sh
python3 -B -m unittest discover -s tests -p test_population_roster.py
python3 -B -m unittest discover -s tests -p test_infill_household_registry.py
python3 -B tools/check_population_roster.py --require-all-homes  # expected refusal
```
