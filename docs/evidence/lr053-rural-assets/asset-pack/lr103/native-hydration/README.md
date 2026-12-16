# LR-103 optional native graphics hydration review, v1

**HOLD: no exact current visual output or authored arms bytes verified.** This is an independent, read-only source and portable receipt tool for OROM PR #90 at `b4b69a392ca76e466fcdce5cdce02d6bed38a5a1`, tree `c22088d6472efbd1a9651ac522fd330dc6aa524b`. It is not an importer, collector, launcher, license grant, or staging approval. This is only the specified five-path startup gate and a separate optional arms slot, not a full import/build/dependency inventory. Stock/assembled sources, outputs, tools and device state were not changed, and no assets or tool archives were acquired, generated or published.

## What is actually required

`game/main.gd:104–108` explicitly checks these five `res://` paths before normal world construction; a missing resource makes stock Main log the error and quit with code 2. All five are generated and absent from the authorized exact source tree and staged source inputs. The tracked recipe names the original CC0 provider and roles; no local current #90 generated-output manifest or byte hashes were available for any of the five.

| Hard path | Documented recipe's original source |
| --- | --- |
| `assets/visual/lighting.hdr` | Poly Haven [Lakeside Dawn](https://polyhaven.com/a/lakeside_dawn), 2K HDR original copied byte for byte |
| `assets/visual/ground_diff.jpg` | [Forest Ground 01](https://polyhaven.com/a/forrest_ground_01), 2K diffuse source converted to RGB JPEG |
| `assets/visual/ground_normal.jpg` | Same material, 2K OpenGL normal RGB JPEG; not DX normal |
| `assets/visual/ground_rough.jpg` | Same material, 2K roughness converted to RGB JPEG |
| `assets/visual/rock/rock.glb` | [Rock 07](https://polyhaven.com/a/rock_07), 1K glTF with exact dependency closure, then Blender decimation / GLB export |

Only if the actual GLB declares it, the exact separately hashed `assets/visual/rock/rock_rock_07_nor_gl_1k.jpg` is a permitted additional closure file, **not** a sixth stock startup name. Unknown/ambiguous paths or external references refuse. No package tries to evade the five-file gate.

The optional model-0 `assets/characters/player_arms.glb` is different. In `game/character_visual.gd:112–133,232–255`, only a valid arms scene creates its visual shell and copied skeleton pose; without it there may be a resource-load log, but the full-body visual remains selected and no authored first-person arms shell is rendered. When available, the actual body `assets/characters/player.glb` is a distinct external prerequisite for an authored-ready visual, not a new slot this plan may replace. Missing arms alone does **not** establish a phone/stone grip defect.

The retained source16 documentation identifies GitHub artifact 16884718147/run 49544759209, its ZIP digest, exact old body/arms SHA values and a comparison base. Those are historical metadata, **not** an exact #90 artifact producer receipt/admission. The optional path can only verify the documented byte pair if both exact bodies and matching generated PNG closure are independently authorized locally and an artifact-origin and #90 recipe-rebind peer receipt have been provided. Tracked Rocketbox upstream/conversion/meshoptimizer MIT grant and source-pin evidence remain part of that distinct review; no old binary was opened or reconstructed.

## Replay and local receipt

Use the frozen `reference/` preimages or an independently pinned exact #90 source snapshot. Twenty expected tracked files (278,428 bytes) are checked byte-for-byte against Git object IDs, lengths, and SHA-256; the source lock itself is independently pinned in code. Python standard library only.

```sh
python3 -B review_hydration.py audit-source --reference reference | cmp - source-receipt.json
python3 -B test_hydration.py
python3 -OB test_hydration.py
```

Seven portable suites exercise exact source facts, refusal and lineage, arms vertex weights/ordered attributes/animation stripping, old hash rejection, HDR/JPEG/PNG headers, bounded GLB geometry and external closure, and safe local file handling. The media in positive portable tests are anonymous in-memory specimens only, including purposely non-renderable image payloads; **no image has been decoded or rendered, no real optional arm/body pair read, and Godot has not been run.**

Only if authorized independently, use `review-main-hard-gate` or `review-original-arms` with the same `--reference`, a dedicated local `--media-root`, a distinct `--approval` file, and an expert/owner-provided `--approved-sha256`. Never trust a disclosure with a hash merely supplied by the person/bundle under review: the caller independently authenticates and receives the approved digest from the project coordinator/reviewer out of band. No fake happy-path ledger is supplied for a real source. Ledger fields validated in `exact_approval`, `check_boot` and `check_arms` bind the source, licenses, recipe/independent lineage and toolchain attestations, slot map and exact SHA/length. The plan JSON is intentionally **not** a valid approval. Unsupported formats fail closed rather than guessing, and the output receipt sets both automatic admissions and runtime readiness to false. Use distinct inputs and no private checkout/homedirs or receipt paths with symlinks. Do not mistake hash-shaped internal attestations for independently checked documents: the exact externally approved ledger must itself be reviewed.

## Possible new CC0 baseline, not recovery

`new-cc0-baseline.NON_RUNNABLE.json` records the exact source selectors, [CC0 declaration](https://polyhaven.com/license), [first-party files API](https://polyhaven.com/our-api), recipe SHA, proposed pinned tool versions and their known/missing hashes. The official PyPI [Pillow 11.3.0 file checksums](https://pypi.org/project/pillow/11.3.0/) pin the selected Linux CPython 3.12 wheel; the [Blender 4.3.2 distribution index](https://download.blender.org/release/Blender4.3/) provides the exact Linux x64 archive name and size. The three vendor file-metadata bodies and Blender archive SHA were not retrievable via the approved metadata surface, so selectors are **not** official exact per-file URLs/checksums, and the plan intentionally cannot run. Current J2 Python 3.12.16 binary identity is observed separately; the hermetic runtime/library/codec/Blender importer/exporter pins, vendor declarations/selected original URLs and checksums, local input bytes and output hashes are still missing. No download or generation was attempted. Do not run the stock network fetch script for this plan.

Only after the verified project owner through the J2 coordinator authorizes a named producer may that producer acquire the exact first-party source set at zero cost, make two clean offline runs with a locked environment and prove byte-identical output manifests. An independent asset reviewer must verify the exact source provenance and compatibility of the **new** baseline. Only a later explicit acceptance permits the separate assembler/launcher owners to incorporate exactly those rows; still no native seat, run, actual import, artistic fidelity, authored avatar readiness, gameplay diagnosis, or Android release proof.
