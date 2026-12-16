# LR-060 · Cattle/calf hoof and forage Foley (standalone)

**Review only; not connected to any animal or game scene.** Exact independent
base [PR #30](https://github.com/Khayom1/orom-game/pull/30),
`e9421b6f6cc0d0ed65f31fcba5396abb15728cd9`. No change to the wired audio
manager/settings, existing fauna voices or loops, cattle movement, herd
placements, pens, ownership, terrain, devices or signing. This small
prototype does not satisfy the whole species or twelve-household request.

## Authored phase/ground distinction

| Age | Phase | Texture and timing |
| --- | --- | --- |
| Cow | Hoof/soil | Lower body transient, unequal cloven contacts, small soil tail |
| Cow | Hoof/firm | Short harder contacts, stronger high-band transient, shorter scrape |
| Calf | Hoof/soil | Weaker shorter contact and slightly higher body component |
| Calf | Hoof/firm | Weaker faster impacts and short high-frequency grain |
| Cow | Forage | Separate grip, plant fracture and light chew; never a vocal cue |
| Calf | Forage | Shorter lighter grip/fracture/chew; never an animal call |

Cattle physically have two digits per hoof ([Purdue Extension](https://www.extension.purdue.edu/extmedia/ID/ID-321-W.pdf)).
Recorded chewing and biting are distinguishable behaviors
([Galli et al.](https://pubmed.ncbi.nlm.nih.gov/28994354/)); none of those
recordings is copied. [FAO's Tajikistan livestock overview](https://www.fao.org/tajikistan/tajikistan-at-a-glance/en)
supports the rural pasture context. Durations, spectra and levels here are
original creative targets, not measured Tajik animals. Near-listener level and
plausibility still need real listening and ordinary-play review.

## Runtime boundary

`game/livestock_bovine_foley.gd` is an optional standalone Node3D adapter.
It cannot invent a hoof strike or chew: an eventual observed gameplay hook
must send an actual actor ID, age, phase, contact substrate, world position,
observer, monotonic sequence and bounded strength. Unknown input, unconfigured
bus, muted Effects/Master, far listeners, missing samples, duplicate
phase sequences and a full pool never start playback. There is no queue or
replacement cry. A single scene-level group admits up to four reserved spatial
one-shot voices; only six clips and 32 recent actor/phase records can persist.
A caller must not create one adapter per animal.

The fixed near limits are 15 m for hoof, 8 m for forage, with intentionally low
gain before distance attenuation. Each pitch remains at its authored value.
Individual ordinary scene pause/process integration, effects volume balance,
near terrain contact synchronization, repeated real grazing, cow/calf age
density, physical smartphone audio and total mobile mix remain acceptance
separate from this test.

## Verified offline audio and standalone native mixer

- Two independent standard-library generator processes on the same Linux host
  produced byte-identical six WAVs and manifest. Total **81,408 bytes**,
  PCM16 mono at 22,050 Hz; zero-valued boundaries, short tails, no clipping.
  Original source/assets only; no third-party assets or new license grants.
- `python3 -B tools/tests/test_lr060_bovine_foley.py -v`: **4/4 passed**
  (determinism, manifest hashes/byte limit, signal boundaries/levels and
  separation of soil/firm/age/forage energy). These are actual WAV/PCM
  data checks, not evidence of sound perceived on a phone.
- The initial isolated native attempt at `4f341ef6ddd12378f6290c54e2a01e707b7ba24b` did not pass. The 9 s editor limit ended without an affirmative successful editor exit. All six intermediate remaps/sample files nonetheless existed; original SHA-256 matched the published manifest, source and cache MD5 matched each remap receipt, all six cached resources were tagged AudioStreamWAV and held **QOA** payloads with exact expected frame counts. The strict PCM-only mixer rejected them. The resulting native capture contained zero near PCM and nonpassing admission checks; zero far/muted PCM alone is not acceptance.
- The fix pins PCM16 for these six asset-local `.wav.import` sidecars only, with trimming, normalization, resampling and looping kept off. [Godot 4.6 defaults to lossy QOA for WAV import](https://docs.godotengine.org/en/4.6/classes/class_resourceimporterwav.html#class-resourceimporterwav-property-compress-mode); do not loosen the loader or change project-wide settings. All authored WAVs are unchanged. The corrective importer and standalone capture passed on the exact source below.
- Native exact source `debed973cb9e7ccc2035f31001b3e0348b4ae8e3` exited successfully for a **fresh** Godot 4.6.3.stable.official.7d41c59c4 isolated import with no warnings/errors. All six source SHA-256s and engine remap source/destination MD5 pairs matched, and each cached AudioStreamWAV held the exact original raw PCM bytes (not QOA). No warm import directory was reused. Full SHA-256 and captured statistics are recorded in [native-pcm.json](native-pcm.json).
- The exact isolated run of
  `godot --headless --path . --script res://qa/livestock_bovine_foley_test.gd`.
  **Passed 27/27**, exit 0, no engine warning/error. The fixture uses an actual temporary Godot bus and
  [AudioEffectCapture](https://docs.godotengine.org/en/4.6/classes/class_audioeffectcapture.html)
  to require nonzero quiet near PCM, silent far/muted/stopped output, and bounded
  simultaneous admissions. The
  [Godot spatial audio API](https://docs.godotengine.org/en/4.6/classes/class_audiostreamplayer3d.html)
  governs attenuation. The nearby six peak amplitudes were 0.00690–0.07703 in captured normalized floats; far, Effects mute and local-stop outputs were exactly zero across 8,192 frames each. Four simultaneous admissions filled the pool, the fifth was rejected, and the original duplicate stayed suppressed. This uses the Dummy output driver in a minimal project, not a listener's actual speakers, the full game mix or any physical A35.
