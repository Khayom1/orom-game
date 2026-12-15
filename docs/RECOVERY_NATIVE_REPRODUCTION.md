# Native recovery controllers and preserved outcomes

Continuing checkpoint, 2026-12-15 16:06 UTC. This is not an LR014 end notice,
source17 APK acceptance or a claim that the physical Galaxy A35 meets30FPS.
Shipping source16 remains1cefb799ad4b6519b02ead0aded31d546c5cdf31.

## Concrete completed observations

- Main independent pause/focus fix: identical11-check observer, original7/11
  versus candidate11/11 with clean logs. Original five clock assertions stay.
  Exact receipts are in integration3de5ac9/docs/evidence/source17/main-lifecycle-native.json.
- Steering: actual imported rigs and unchanged wheel/seat/hand targets,
  original76/90 versus candidate90/90, clean logs. The fixed pose is published
  as7957a25687de14c0765fb6d49631a640837b9dcb. Real cabin/palm acceptance remains
  separate. The rejected02 typed-array attempt, including1,580 raw SCRIPT ERROR
  entries, has not been reclassified or deleted.
- Rural LAN03: original source16 diagnostic15:48:53.611–15:51:35.226UTC,
  exit1 with228 checks/five downstream failures and12 service traces. Bakery
  was open/staffed, stock12, peer1.79794m away, but host courtesy age was only
  19.8969123333334s. The client's clock comparison was invalid. Product's20s
  rejection was correct. Original runtime94fa114a… was restored byte-for-byte.
  Integration3c8ff4f changes only the fixture to await the host's actual clock;
  the corrected uninstrumented acceptance run remains pending.

The27 original steering/LAN logs, reports and receipts are durable in
[OROM-steering-LAN03-original-diagnostics-evidence.zip](https://chatgpt.com/library?file_id=libfile_6da9291dc12c819181012e1fb378bca8&account_id=bedc8365-da9d-43be-8bce-3927852174b6):
2,677,993 bytes,32 members, SHA256
74dda30b05b564be48a08404a8c194991fb05a2dab1d656be2332b86a841d8da.
Root original paths were steering-before, steering-contacts-02 and03; no
steering-contacts-01 was invented. Copied instrumented runtime code is excluded
from the media archive, with its45,265-byte length/hash recorded separately.
The published diagnostic controller and exact source make that instrumentation
reviewable without copying repository code into the evidence Library.

## Reproduction safeguards

The newly checkpointed Main/steering controllers require an explicit40-character
baseline commit and a new output directory. They must never silently compare a
corrected checkout HEAD with itself or overwrite a previous failure. Private
regular runtime files are restored in finally, read back and hashed. Actual
argv, UTC boundaries, source/observer hashes, raw log and report are preserved;
official engine and controller hashes are checked before/after. Candidate raw
engine errors, warnings and leaked resources reject acceptance.

These stricter controller bytes passed Python compilation/CLI parsing only in
this checkpoint. They were not used retroactively to produce the older native
receipts. In particular, older steering03 did not record a controller hash;
its original source/observer/engine/raw outcomes remain exactly as captured.

With a private writable checkout and a previously hash/header-validated imported
asset view, the new commands are:

```sh
python tools/recovery_main_lifecycle.py --project /path/to/private/project --engine /path/to/verified/Godot --baseline-commit e32311951a37048cc787dca876f8a78e4ec18dd3 --output /path/to/new/main-replay
python tools/recovery_steering_contacts.py --project /path/to/private/project --engine /path/to/verified/Godot --baseline-commit 3de5ac9eb363a7432c3bce992966bf3d666c8213 --output /path/to/new/steering-replay
```

The original90s limit for each engine remains unchanged. These invoke ordinary
headless runtime, never editor/import/export against borrowed caches. Engine
must hash f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3.
Actual native pose/notification results are not renderer FPS, complete gameplay,
OS event delivery, human listening or physical-device performance results.

LR026 is acknowledged: no immediate owner action is needed. Authorized work
continues, while later physicalA35 FPS/thermal/device audio checks remain
explicitly pending. LIVE inbox stays separate and read-only.
