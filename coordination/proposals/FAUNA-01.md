# FAUNA-01 — lead-owned integration proposals

## FAUNA-LEAD-003 — package original Fauna audio notices

- Sender: OROM Fauna / FAUNA-01
- Recipient: delivery/integration lead
- State: PROPOSED; shared files not edited
- Source baseline: `1cefb799ad4b6519b02ead0aded31d546c5cdf31`
- Dependency: scoped candidate review, preserved source16 delivery, fresh combined acceptance

The nine WAVs are imported resources under the existing all-resources export.
The new manifest and license also need explicit inclusion in the distributed
package. Apply this exact patch after reviewing the current shared preset;
rebase it if the lead has changed the line. Preserve all other include entries.

```diff
--- a/export_presets.cfg
+++ b/export_presets.cfg
@@
-include_filter="assets/surfaces/distant_ridges.json,assets/vehicles/audio/*.json,assets/phone/music/*.json,assets/build_info.json,assets/surfaces/sources.json,assets/visual/asset_manifest.json,assets/dialogue/*.json,assets/characters/*.json,assets/characters/LICENSE*,assets/wildlife/*.json,assets/wildlife/LICENSE*,assets/audio/*.json,assets/vehicles/manifest.json,assets/settlement/manifest.json,assets/rural/manifest.json,assets/rural/LICENSE.txt,assets/rural/baked/*.res,assets/rural/baked/manifest.json,assets/rural_fauna/*.json,assets/rural_fauna/LICENSE.txt,assets/rural_vehicle/manifest.json,assets/rural_vehicle/LICENSE.txt,assets/rural_vehicle/audio/*.json,assets/vehicles/LICENSE.txt,assets/phone/manifest.json,assets/phone/LICENSE.txt,assets/audio/NATURE-RECORDING-LICENSES.txt,THIRD_PARTY_NOTICES.md"
+include_filter="assets/surfaces/distant_ridges.json,assets/vehicles/audio/*.json,assets/phone/music/*.json,assets/build_info.json,assets/surfaces/sources.json,assets/visual/asset_manifest.json,assets/dialogue/*.json,assets/characters/*.json,assets/characters/LICENSE*,assets/wildlife/*.json,assets/wildlife/LICENSE*,assets/audio/*.json,assets/vehicles/manifest.json,assets/settlement/manifest.json,assets/rural/manifest.json,assets/rural/LICENSE.txt,assets/rural/baked/*.res,assets/rural/baked/manifest.json,assets/rural_fauna/*.json,assets/rural_fauna/LICENSE.txt,assets/rural_vehicle/manifest.json,assets/rural_vehicle/LICENSE.txt,assets/rural_vehicle/audio/*.json,assets/vehicles/LICENSE.txt,assets/phone/manifest.json,assets/phone/LICENSE.txt,assets/audio/NATURE-RECORDING-LICENSES.txt,THIRD_PARTY_NOTICES.md,assets/audio/fauna/*.json,assets/audio/fauna/LICENSE.txt"
```

Add this original-work entry to the existing Original additions section of
`THIRD_PARTY_NOTICES.md`, keeping all current third-party attributions intact:

> The nine finite goat-call-like and split-hoof cues in `assets/audio/fauna/`
> are original authored synthesis dedicated under CC0-1.0. They are not field
> recordings. Source recipe, hashes and license are included in
> `assets/audio/fauna/manifest.json` and `assets/audio/fauna/LICENSE.txt`.

Acceptance: export the exact reviewed combined source; inspect the exported
package for all nine WAV resources, manifest and license; retain normal signing,
ARM64-only ABI, source provenance and original Android/soak gates. This helper
will not start another full Actions/export run or change the preset directly.

## Runtime interfaces and fixture teardown

No main/save/LAN change is required to activate the goat, gait, manager, local
planner and audio changes: the existing main initializes `RuralFauna.setup()`
after its soundscape. User Nature/Effects gains remain shared bus controls.
Inspection/smoke keep their initial audio policy; new Fauna capture explicitly
enables its disclosed audio fixture.

The manager now exposes `shutdown_audio()` and `audio_retired()` for an explicit
whole-world teardown observer. Native WAV playbacks are stopped idempotently on
ordinary exit; accelerated fixed-delta fixtures must observe actual mixer
retirement instead of treating several simulated frames as a wall-time delay.
The new Fauna fixtures do this in their own files. No original QA file is edited.

## FAUNA-02 candidate / rolling continuity

LEAD-FAUNA-002 and the rolling backlog were read. Functional hens remain a
**CANDIDATE_NOT_ASSIGNED**, with no new bird files or claims. FAUNA-01 is the one
current primary assignment. A subsequent poultry task needs a frozen goat
candidate/handoff, an exact source/branch and a granted spawn/persistence/LAN
contract before integration or feature acceptance. No early switch is requested.
