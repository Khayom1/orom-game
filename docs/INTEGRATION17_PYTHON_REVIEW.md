# Integration17 Python review

The original full Python suite is now **338/338 PASS** in the new reviewed checkout. This result applies to base `1a4f06f39e851dfb640b876a29a2769231714b5b` plus the one declared notice-test correction and the byte-identical local texture materialization described below. It does **not** replace or relabel the original result of 336 passes and two failures.

The base tree is `1f5440ddfa7d008c58c8fed3cfbd0281b85d10ef`. The old `/tmp/orom-integration17` remains an unchanged source/prepared-input donor for the separate performance comparison. All work here is in `/home/agent/orom-integration17b`, branch `integration/orom-17-reviewed`.

## Observed failures and narrow corrections

| Original failure | Evidence and cause | Correction and retained acceptance |
|---|---|---|
| `test_delivery_notice_gate_reads_actual_license_text`: `15 != 13` | The existing `tools/check_apk.py` correctly required 15 shipped notices. The synthetic archive test retained the former count of 13. | Only this positive test method changed. It now asserts the literal count 15 and independently requires both `res://assets/audio/fauna/LICENSE.txt` and `res://assets/vehicles/instruments/LICENSE.txt`, including their exact Android ZIP member paths. The assertion is not derived from `len(NOTICE_REQUIREMENTS)`. |
| `test_runtime_needs_no_web_asset_or_unsupported_gltf_extension`: containment assertion false | The prepared consumer view used external symlinks for the character PNGs. Resolving an otherwise correct relative GLB image URI therefore left the consumer's `assets/characters` directory. | Only the 48 referenced external texture symlinks in the new checkout were atomically replaced by private regular files. Their 36,210,400 bytes are identical before/after and to the donor. All original image URIs now resolve inside the new character directory. No test condition, GLB, texture content, import cache, or runtime code changed. |

The original missing-notice, noncommercial speech-license, MIT permission-text, and wind-author negative tests remain unchanged. An AST comparison found only `test_delivery_notice_gate_reads_actual_license_text` changed in the Android test file. The entire character test file remains byte-identical, SHA256 `797613e6a87b78572f73db71e9d70a93beb645668d442f096554a3fd10b11302`.

## Prepared inputs and donor preservation

The unmodified strict `recovery_import_view.py` helper checked **1,260 input entries**, preserved existing identical files, and created **1,040 consumer links** in 0.867 seconds. Its source/destination HEAD checks both used the exact base commit. Its helper SHA256 is `5a61cea4e1733e686f9da22a89726edf82ab16442887fe962cabe279f2427ad9`.

Before replacing a texture link, the localizer checked the original GLB header/JSON image URI, canonical path, prepared-receipt hash, exact symlink target, donor hash, and that the destination was an untracked consumer-owned link. It wrote an independent temporary file, flushed it, and atomically replaced that link itself. It never wrote through the link. It then verified the new regular file, distinct inode, internal containment, unchanged hash, and unchanged donor. All eight human GLBs remained unchanged.

`import-view-proof.json` describes the **initial** link preparation. The separate localization plan/result records the 48 subsequent private copies; the original preparation receipt was not rewritten to disguise that history. A future consumer of this checkout must create its own current input receipt.

All 1,260 prepared bytes/hashes and the complete tracked-source inventory were checked before and after the full suite. The new checkout's before/after JSON inventories are byte-identical. The old donor's HEAD, tree, tracked bytes, and prepared input hashes also remained unchanged. No editor, importer, exporter, cache rebuild, renderer, Godot runtime, Android process, or CI job was launched.

## Actual full-suite result

The original command was executed **once after these corrections**, without selecting away either failing test:

```bash
cd /home/agent/orom-integration17b
python3 -m unittest discover -s tests -p 'test_*.py' -v
```

| Run | Source/layout | Result | UTC interval | Duration |
|---|---|---|---|---|
| Preserved original | Original exact `1a4f` donor and external character links | 336/338; two failures; exit 1 | 2026-12-15 17:11:43.355946–17:11:57.194310 | 13.184 s unittest; 13.838 s recorded wrapper |
| Reviewed new checkout | Same base plus declared positive-notice fixture and private identical PNG copies | **338/338; exit 0** | 2026-12-15 17:17:20.155733–17:17:37.461880 | 15.118 s unittest; 17.306 s including verification |

These are Python source, actual prepared-asset, and synthetic-archive checks. They do not constitute a new APK, native visual/audio approval, Android acceptance, physical A35 test, or performance comparison. The elapsed Python times are retained as execution records, not speedup measurements.

## Raw receipts and durable evidence

The original failures, full successful log, source/donor/input inventories, preparation receipt, and localization plan/result are preserved under `build/` and in one unchanged-byte evidence archive. Repository source files and raw assets are excluded from that archive.

| Evidence | SHA256 |
|---|---|
| Original failed log | `4a0cea2c995bfbb9f6414a7c5ce0777afeb3220cb76ef8b9f0af2ff90e4b898b` |
| Successful `integrated-python-17b.log` | `e9417440b2c1c8ebdb7f3d6769e392f29d6e9ba25682e602cdf9f71d7bc02159` |
| Notice-fixture diff receipt | `324f9103973265ac65cb8699013c39c882c45044f34d07b3c7028e2ab748ae53` |
| Initial `import-view-proof.json` | `3dbaca48321380d0bbbcd16da6214addfc893eeaf4a94b1cf12295ce9fb91b67` |
| Texture localization plan | `b7937c5595c403a2e3eccfb9a012df62e29ff008fa697858503c2281e0dfaa51` |
| Texture localization result | `18b6aee892fc84165e2f5ba290ad5852b19b5feb05ac737d077f5b668f54b353` |
| Identical new-checkout before/after inventory | `7696340f7eb6f606032c7a0f419b077f89b8a88f4ab37c1a8ca5f1f3dcdeaf83` |

The durable archive is **`OROM-Integration17-Python-review.zip`**, 2,002,467 bytes, 15 members, SHA256 **`8b2740be683ea7caa3314b40dcbd818afee196a014cff1ae06ecee6dce2cb91d`**. CRC, each archived original, the final saved-file hash, and identity metadata were verified. Saved-file ID: **`libfile_9371e5ea825c819188cc2524716cbc7c`**, version 0.

Local full receipts are `build/integrated-python-17b-run.json`, `build/integration17-input-preparation.json`, `build/character-texture-localization-result.json`, and `build/integration17-library-receipt.json`. The preserved original log/receipt retain the `original-integrated-python-1a4f` prefix. Publication and combined native acceptance remain separate lead-owned steps.

## Subsequent steering-grip integration: 0eaa863

After the 338-test result above, the lead authorized the exact seven-file delta from steering candidate `0eaa863ffe32060ca7be086efd648ed705b40bf6`, tree `785c2938fe23e2ee7e256cd5e9443b1cc0bad1b7`. The candidate's base is `62e8fbbfa8cc9424f8f05d0b39af3e91f89c31b2`. Before copying, all four existing runtime files in this checkout were independently proved byte-identical to that base. No merge or overwrite of a different runtime version was required.

The seven files copied directly from the candidate's Git blobs were:

- `game/character_visual.gd`, `game/product_world.gd`, `game/rural_driver.gd`, and `game/vehicle.gd`;
- `qa/steering_grip_quality_test.gd` and `tests/test_steering_grip_quality.py`;
- `docs/STEERING_GRIP_QUALITY_17.md`.

The copied candidate document retains its own earlier failure and pending-test chronology verbatim. It is not rewritten to turn those historical observations into passes. The lead separately supplied later candidate evidence of 120 skin-contact checks, 90 retained steering checks, 23 original cabin checks, and six Mobile images, including its inspection of idle/turned views. Those are prior candidate results, **not a new native or rendered acceptance of this combined checkout**.

This delta supplies real wheel frames and hand bases to the local, remote, and rural NPC driver paths, with bounded steering-specific finger contact. The static scope guards retain the non-driving contacts, reach/limb support, forces, seat/exit and camera functions, and the original steering/cabin gates. The visible old wheel-rim wedge and broader art limitations remain open. No new wheel model patch, hand mesh replacement, raw asset, or other candidate was absorbed.

### Asset integrity and new checks

Canonical manifest contents and their generator/check functions were read before considering metadata updates. None of the four changed runtime paths is a source-hash input to the existing canonical asset manifests, so **no manifest was regenerated or edited**. All 1,260 prepared raw/import/cache files in the new checkout and all 1,260 corresponding donor files retained their exact bytes and SHA256 values. The old donor's complete tracked source, HEAD and tree also remained unchanged. This includes every GLB, texture and audio file; the separately preserved 48 private character-texture copies retain their earlier identical content.

The original complete Python command was run once after this delta. It now includes the candidate's six additional static tests:

| Check | Actual result | Recorded execution |
|---|---|---|
| Complete Python discovery | **344/344 PASS, exit 0** | 2026-12-15 17:24:57.258231–17:25:11.200270 UTC; 13.618 s unittest, 13.942 s wrapper |
| Existing read-only asset/provenance gates | **8/8 PASS, exit 0** | Phone, settlement, rural, rural pickup, fauna geometry, fauna audio, cabin artwork, and original cabin model reconstruction/preservation |
| Source and prepared-input checks after execution | PASS | Every copied file still equals its exact candidate Git blob; only the four authorized existing runtime files changed; all donor and prepared-input bytes unchanged |

The checks ran sequentially from 17:24:55.459549 to 17:25:11.200854 UTC. There was no engine, importer, exporter, renderer, native mixer, APK, Android, or CI execution. The earlier 338/338 and original 336/338 records remain intact and describe their own earlier source/layout states.

### New preserved evidence

| Receipt | SHA256 |
|---|---|
| `steering-integration-before.json` | `6d283ccd76bd12a0edffabaa8b56032d462938e62d9bcab13c4927dfafaf7a70` |
| `steering-integration-after.json` | `5fac021571fe675ff609901050489a3e4b3cb222df147393d151d59b94570007` |
| `steering-integration-checks.json` | `ebbb6aac50250ab9db6bcefd54987d7bc8407c6a678c471f0f3019e88ba39047` |
| Full `steering-integration-full-python.log` | `21b9cf91439bb81d2de211f9bba4dbbff4ad0b80cef3ee1b5e60cf04e18ed77d` |

The new evidence archive is **`OROM-Integration17-Steering-review.zip`**, 1,631,520 bytes, 14 members, SHA256 **`53c7f33c03d28a608e9a0ccb6e1539fcebba38ff256c416bef18678b00cc6fee`**. It contains the original nine check logs, before/after inventories, check/result receipts and an archive manifest; it contains no repository source or raw asset copies. CRC, member hashes, final saved-file bytes and returned identity metadata were verified. Saved-file ID: **`libfile_50b73789f60c8191a9d84564edd59bb9`**, version 0. The earlier 338-test archive is preserved separately, without replacement.

The current source changes remain uncommitted for lead review/publication. The old immutable performance donor still pins `1a4f`; this new combined source must receive a new identity before any source-bound native comparison or release claim.
