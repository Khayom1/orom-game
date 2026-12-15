# OROM0.5 — source16 accepted development delivery

Checkpoint:15December2026,14:09UTC. Engineering session remains **ACTIVE**.
This preserves the current tested product while later quality candidates stay
isolated. It is not an assertion that every long-term OROM requirement is done.

## Exact source and original run

- Product commit: `1cefb799ad4b6519b02ead0aded31d546c5cdf31`.
- Product tree: `f8faa0893de3858cf0817f9612856d8917aff082`.
- [Original Actions run49544759209](https://github.com/Khayom1/orom-game/actions/runs/49544759209), attempt1: both jobs SUCCESS, completed13:55:35UTC.
- Native Android ARM64, package `com.orom.stillwaters`, version0.5.0, versionCode16, minimumSDK24/target36. This is a development/debuggable build.
- [Exact source](https://github.com/Khayom1/orom-game/tree/1cefb799ad4b6519b02ead0aded31d546c5cdf31) and [GitHub source archive](https://github.com/Khayom1/orom-game/archive/1cefb799ad4b6519b02ead0aded31d546c5cdf31.zip).

The lead downloaded all five original delivery artifacts plus the original
prepared-assets archive. Each actual provider ID, source/run/attempt, size,
SHA256, ZIP CRC and extracted member inventory was verified. Final original
run/job/artifact metadata was re-read and matched. Some already-finalized
archives were collected while later original CI steps were still executing;
the final immutable artifact metadata remained identical. No CI rerun or
replacement APK was substituted.

The unchanged exact-source `tools/assemble_delivery.py` then independently
accepted and assembled the bytes, source archive, actual media, reports,
licensing and selected originals. It verified98 native reports and all30
required report contracts. Counts describe inspected reports, not a quality
score or an assertion of98 independent gameplay systems.

## Files ready for the owner

| File | Actual durable copy |
| --- | --- |
| Signed ARM64 APK | [OROM0.5 source16 APK](https://chatgpt.com/library?file_id=libfile_62208d6219ec81918d487d8c67cdb74c&account_id=bedc8365-da9d-43be-8bce-3927852174b6) |
|64.75-second native gameplay MP4 | [Gameplay with original engine mix](https://chatgpt.com/library?file_id=libfile_b783fa045424819187223182cd0cfec2&account_id=bedc8365-da9d-43be-8bce-3927852174b6) |
| Generated evidence archive | [Original reports, media and receipts](https://chatgpt.com/library?file_id=libfile_a30cdbae062c8191bb8b3c34c94efb37&account_id=bedc8365-da9d-43be-8bce-3927852174b6) |
| Tajik installation/evidence guide | [INSTALL_AND_EVIDENCE_TG.md](https://chatgpt.com/library?file_id=libfile_f45d1c5906d48191bbd6fe99c6defcee&account_id=bedc8365-da9d-43be-8bce-3927852174b6) |
| Exact delivered hashes | [SHA256SUMS.txt](https://chatgpt.com/library?file_id=libfile_d3ac246e9fb48191915ccd587e866d67&account_id=bedc8365-da9d-43be-8bce-3927852174b6) |
| Delivery inventory | [DELIVERY_MANIFEST.json](https://chatgpt.com/library?file_id=libfile_98d36230a1048191bd437110443c4959&account_id=bedc8365-da9d-43be-8bce-3927852174b6) |

APK169,936,436bytes; SHA256:

`6500525412914af9fd29e523c77872142275a533bb189ab1bf9e364b8596239f`

Independent official apksig8.6.1 verification: v2/v3 true, zero signature
errors/warnings. RSA certificate SHA256:

`f7f91fe09624813a3974e320ddbd7a2f888a5b1363fe5097b1621bff351c8162`

This is the established0.5 development signer; no production key was made or
published. The older0.2 signer differs. Do not remove an old installation and
its data to force an update. Preserve it until its data has a verified recovery
path. A physical-device upgrade/backup/restore test has not occurred here.

## What was actually verified

The binary manifest and both native ELF libraries independently establish
ARM64, the exact package/version and only INTERNET plus RECORD_AUDIO. The
delivery contains no Android QA launch flag. All13 packaged attribution
notices match the source's checker. Microphone access is requested by the
actual in-game call path; the single-player product remains offline first.

Android runtime evidence is the separate **x86_64 SwiftShader QA export**:
11input/lifecycle,20phone/media,9FPS controls and23native microphone/LAN checks.
An additional independent audit recomputed33 derived checks against185 stable
input files. Movement and independent camera input were observed, real jump
input incremented its counter, three touch owners were handled, and resume
produced zero position drift. The actual360×640 JPEG remained hash-identical
after process restart and the gallery reopened it. One JPEG byte stream is
archived; the second real adb pull/hash comparison and reopened-view snapshots
are separately retained test evidence.

Two native microphone calls delivered48+37 packets of440bytes,37,400bytes in
total, matched between Android send counters and the independent Linux
receiver. Both hangups stop capture and transmission; the final offline cold
restart leaves them disabled despite retained permission. These are real
virtual-driver PCM captures, not injected synthetic transport samples. Large
discarded-frame counts and peak amplitude7 are recorded: this proves lifecycle
and LAN transport, not acoustic quality. Android has37 retained app-process
subsystem warnings/errors including7 E-level lines; successful later rendering
and cold starts are observed. There are no discovered Godot warning/error/fatal
lines, game fatal exception or ANR in the inspected logs. Do not shorten that
to a claim of completely warning-free Android.

The ordinary native session ran1440.008482real seconds, advanced1439.972119game
clock seconds and made31ordinary autosaves. There are25minute observations,
289process heartbeats and a checksum/length-verified ordinary world save.
Orphan-node count remained zero. This is a headless native stability/day-cycle
test with ordinary AI/audio/autosave enabled, not an audible listening test or
device battery/thermal measurement.

The native gameplay movie contains1295encoded frames at20fps,64.75seconds,
1280×720 H.264 with the actual48kHz stereo engine mix retained asAAC. The
real-input observer has39passing checks and399movement observations including
jump, wading, swimming, camera switching and return to supported shore. Its
20fps is recording cadence, not measured phone performance. The separate
17.85-second NPC obstacle movie and7checks are retained. In-phone video remains
an actual **silent AVI**; it must not be confused with the mixed-audio gameplay
MP4. Numerical audio checks are not subjective listening approval.

Fifteen original source-bound screenshots were directly inspected by the lead.
The receipt records visible shortcomings as well as accepted scope. The palm,
dashboard, nearby terrain and goats still need artistic work. Passing unit,
native or rendering gates alone does not establish cinematic realism.

## Profiling and0.4 comparison

The original CI profile covers coast, phone home/camera, village street/home,
Bogiston, Chashmasor and orchard. It records actual60-frame render samples,
draws, primitives and memory under Godot4.6.3 Mobile on Linux llvmpipe LLVM20.1.2.
Those short software samples range from3.20 to6.99FPS. They are **not Galaxy A35
results** and do not promise30/60/120FPS on the phone. The inspection profile
disables ambient audio and persistence; the shipped Settings benchmark records
ordinary gameplay separately. Cap selection and measured FPS stay distinct.

A fresh controlled0.4/source16 coast comparison is a separate supplement with
the same real backend/view. Invocation01 correctly failed at external-harness
GDScript inference after successful preparation. Only two readiness locals were
explicitly typed; both actual native parsers and all52existing Python tests
then passed. The original failure is preserved. Full corrected ABBA execution
is pending at this checkpoint. No historical lost profile, old0.2 APK or new
unaccepted candidate is represented as current comparison proof.

## Preservation and continued work

Machine-readable [acceptance receipt](evidence/source16-acceptance/ACCEPTANCE.json)
contains exact artifacts, hashes, durable file IDs, source and limits. Full
raw reports/logs remain in the generated evidence archive; repository source
is kept in Git and is excluded from that archive. The session-specific
read-only collector audit script is preserved for attribution, including its
original absolute environment paths; the general recovery tools remain the
reusable route.

The inbox was re-read at its original owner-managed branch throughLR-021;
it was not modified or merged. Coordination commits record actual Terrain
progress and Fauna's last observed claim, preserving separate writers.
Source16 is safe before integration. The hand, night-sky, cabin, Terrain and
Fauna candidates are **not in this APK**. They need their own reviewed combined
source and full Android acceptance before being presented as a newer delivery.

Outstanding product limits include coarse human/animal/interior art, one
MetaMMS base Tajik voice underCCBY-NC4.0, bed-edge rest without lying sleep,
limited road traffic and farm ecosystem, no live vehicle mirrors, silent
in-phone AVI/no portrait depth, no Opus/AEC/encrypted LAN/media sharing/host
migration and no physical A35/two-phone/audio-listening assessment. Existing
world/vehicle/phone/LAN/save functions are preserved; these limits remain active
engineering requirements rather than completed claims.
