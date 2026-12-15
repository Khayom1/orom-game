# Source16 recovery and continuation

This document records recoverable work and missing proof. It is not a final
Android acceptance or a promise of continuous execution outside the supported
session. The authoritative request inbox is the separate `live-requests`
branch; it is never merged or modified by engineering.

## Durable identities

- Published source15: `5ca979591d8760753b10b6f8de190d0eee429306`.
- Initial recovered19-file work was preserved with integration in28files at
  `b7e03fcf9258b6e2ec2d1a891f46c4c5728de769`, branch
  `recovery/orom-16-render-phone`. It explicitly predates later music/FPS/input
  corrections and is not a verified APK.
- Source15 Actions49526134628/job152478233621 failed after the herd-only capture
  assertions and before APK export. Original raw log:621338UTF-8bytes,
  SHA256 `dbdcd57ae6aad7f8827e77d3a1fcb852acaa843148a9a01904348ed7ca3f1ce3`.
- Latest independently accepted recovery APK is code11/source
  `89b6485d1ed5b9313c1d4e9964335bd3ea23105b`, run49512732095. APK SHA256
  `163cea82c0c49129d3a0b3a9248b4b84e35add2631140035bf39faa9a513b6b4`.
  It lacks the later NPC/HUD/audio/startup and source16 work.
- Local source16 evidence packet `OROM-source16-local-checkpoint-evidence.zip`
  is durably saved for the owner:6503400bytes, SHA256
  `c8af8c126c734d64006318947308196791add89aae85a718dde66071dab8839e`.
  Its27 files include actual eight phone images, native logs/source receipts,
  music pause evidence and the explicitly partial70-second normal observer.
  Every report states its source boundary; these are not final Android artifacts.

## What was actually lost and recovered

The executor replacement removed prior `/tmp` and `/home/agent` files. Surviving
workspace/Git state and the collaborating agents recovered all19 candidate
source files. The source15 local matched-profile raw packet and the interrupted
20-minute normal-soak raw packet were not recovered. Do not label either as
available final evidence or as a completed24-minute run. Source15 CI raw logs
were fetched again and byte-verified through the authorized connector.

The engine was restored from the official4.6.3 distribution. Its executable
SHA256 is `f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3`,
build `7d41c59c457bd5a245092b4e7eb2d833e3b3f8c3`. The environment's default4.7.2
and one truncated old binary are not substitutes. Private Mesa25.0.7-2+deb13u1
was restored from verified Debian metadata: package SHA256
`caf2f7d296b7522efe74e40a74bce762a3ce84c33b53b5e54e1248ac2e0a13a5`,
actual libvulkan_lvp SHA256
`0004262f4dc95585492d55925face67a79a7c869ad8760b42ae01bd0bdb807a2`.
Actual rendering reports Mobile/Vulkan llvmpipeLLVM19.1.7/256bit, not A35.

94 missing raw assets were restored byte-for-byte from an existing verified
prepared-assets receipt;136 tracked assets remained intact. Fresh import and
bake completed using the official engine. No stale `.godot` cache was treated
as source or evidence. The original0.4 checkout is again at the exact
`200f89d7a3a46e84c674d93ce3d2e8aedd45a401`; its profile must be reproduced and
explicitly labeled after this recovery.

## Acceptance path

Publish coherent source checkpoints with clear local/CI status. Before final
delivery, both the full Android job and `offline-session-soak` must pass for the
same exact feature commit. Download and independently inspect all five required
artifacts with provider digest, ZIP CRC, extracted byte identities, raw logs,
APK v2/v3 signer/ARM64/manifest/notices/source, actual Android inputs and native
render/audio evidence. The new owner FPS/benchmark must pass cold setting,
ordinary Mobile and actual Android touch gates; cap selection is not real FPS.

Use `tools/profile_compare.py` only after source freeze, with no competing
engine process, exact0.4/current source, the pinned engine and matching renderer.
Keep its inspection-mode audio/autosave exclusions explicit. The separate normal
day and owner-operated shipping benchmark preserve those normal services.

Save generated deliverables/evidence durably at meaningful milestones. Never
publish a private signing key, token or temporary signed download URL. Source
belongs in the existing Git repository; generated proof has its separate owner
storage. If evidence is lost again, mark it missing and reproduce where possible
rather than rebuilding a successful receipt from narrative memory.

Full natural distinct Tajik voices, subjective audio listening, high-fidelity
human/architecture art, complete general traffic and physical GalaxyA35
performance remain separate unfinished requirements. Follow the execution
ledger and live inbox; a recovery checkpoint does not cancel them.

## Additional coherent source recovery

`529e922568c8ba131bc86a900ba99f38cc713bb1` on the same recovery branch
preserves49 source/docs/workflow files frozen2026-12-15T12:42:03.950251Z.
Snapshot SHA256 dcb3bc38dfd1681580462f2fcc74550ccfa5a3b6f0fa1682f1efd9299d9b2776;
921686UTF-8bytes. All49 published blobs were independently read back with Git
and compared to their recorded SHA256. Later successful GUI event-fixture
corrections and delivery numeric-schema fixes remain subsequent work until
the next feature checkpoint; this recovery commit is not an accepted APK.

## Additional generated evidence preserved

- `OROM-source16-render-comparison.zip`:26files,15511110bytes,SHA256
  298e2faa93c88c77092954bf6e2b38cbf4f5850588c746016e4178b1d9e94c9b.
  Actual44/44MobileABBA,18PNGs,8timedpasses,433convergenceobservations.
  All23declaredsources match529e922 byte-for-byte. No orchardFPSgain claim.
- `OROM-source16-fps-benchmark-evidence.zip`:21files,2152733bytes,SHA256
  502c3ea0b89e95f4619622a2d4418a30aec110ca6ee983c260dbc3259198a3ec.
  Actual22/22MobileGUI/benchmark,39native meter and21cold-process checks,
  original4PNGs/two real recordings/rawlogs/source hashes/independent maths.
  DisplayedFPS window and later post_draw state are explicitly distinguished;
  the render callback is not Android presentation timing. These local owner
  reports correctly say embedded source unavailable; CI must supply it.

Both archives were saved durably with their raw hash manifests. They supplement,
not replace, final exact-source Actions/Android/full-day acceptance.
