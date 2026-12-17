# OROM texture-only GLB transport

This offline Python tool packages existing, independently licensed GLB files. It
stores identical embedded image payloads once and rehydrates the **original
GLB bytes**, not just a visually equivalent shape. It leaves one-off textures,
vertex data, animations, rigs, JSON, and chunk padding intact. It is not a
Godot importer, mobile runtime mode, or format to embed in an APK.

This builds on the repository's [earlier transport evidence](https://github.com/Khayom1/orom-game/tree/8639b6c9bad683f58508484c7f60971b927a162b/prototypes/jarvis4/npc-family-compact-baseline).
The independent format here pools repeated images only, can restore to disk,
and rejects extra files, unbounded metadata and partial/incorrect reconstruction.

## Commands

Python 3.9+ and the standard library. No assets or dependencies are downloaded.
Pack a pair of authored same-identity revisions or compatible LODs:

    python3 texture_pack.py pack --compare-zip characters.glbz f01m01.glb f01m01_motion.glb
    python3 texture_pack.py verify --sha256 TRUSTED_ARCHIVE_SHA characters.glbz
    python3 texture_pack.py unpack --sha256 TRUSTED_ARCHIVE_SHA characters.glbz restored
    cmp f01m01.glb restored/f01m01.glb
    cmp f01m01_motion.glb restored/f01m01_motion.glb
    python3 -m unittest -v
    python3 -O -m unittest -v

Use the archive SHA from a trusted receipt. Checksums stored in an untrusted
archive detect corruption, not authorship. The package is deterministic for a
fixed Python/zlib toolchain, filenames, and original bytes. For ordinary ZIP
comparison both archives use deflate level 6 and fixed timestamps.

A GLB must be version 2 with one embedded BIN chunk, no external core image
URIs, and embedded JPEG/PNG/KTX2/WebP image buffer views. This validates bounds,
format signatures and byte integrity; it does not decode or certify the art.
File and batch limits are 64 MiB per model, 1 GiB restored total, and 1024 models.
Archives are single disk, no comments or Zip64. Files are read one GLB at a time.
Extract to a new folder only; never extract ZIP members directly.

## Actual measured pair

One provisional fictional identity, F01M01, using its 2,740,204-byte GLB and a
2,775,304-byte motion derivative, not different people or production assets.
The eight embedded texture blobs matched byte-for-byte across the two files.

| Measurement | Bytes |
|---|---:|
| Original GLBs together | 5,515,508 |
| Ordinary ZIP, deflate 6 | 4,555,149 |
| Texture pool ZIP, deflate 6 | 3,092,510 |
| Difference from ordinary ZIP | 1,462,639 smaller (32.11%) |

Both files were rehydrated, SHA-256 verified and compared against the originals
byte for byte. See `actual-pack.json` for the exact input and archive digests.
Eighteen tests pass in both normal and optimized Python. Negative controls include
changed textures and model literals with valid ZIP CRCs, malformed GLB chunks,
non-image pooling, wrong digest, path-shaped inputs, symlink/extra/duplicate
members and partial extraction. No reference photos, raw art, or archive payload
are supplied here.

This comparison is **transfer-size evidence only**. It does not measure Godot
import, installed APK size, RAM/VRAM, rendering performance, enabled roster
coverage, or approval against the close-range visual reference. In a heterogeneous
roster, fewer images may match; do not extrapolate the measured saving to 159 people.
