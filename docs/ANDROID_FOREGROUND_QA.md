# Android937: launcher modal intercepted the input test

Source `93745827c7cb85914334858dacc3af3cb65bbfd8`, Actions run
`49489877002`, job `152353657068`, failed the native Android input phase.
The native Linux gates, Vulkan still captures and signed ARM64 export had
completed, but **Android input, phone, voice, final movie and final profile were
not validated by that run**. Earlier accepted Android evidence remains attached
to its own source; it is not evidence that 937 passed.

## Observed cause

The failed artifact `16855494678` contains a real `cold.png` and a 15.135-second,
30-frame screen recording. The initial image and the whole recording visibly
show Android's **“Pixel Launcher isn't responding”** modal over OROM. NPCs
continue moving behind the modal, while no joystick appears. The raw WindowManager
record identifies the dialog owner as `com.google.android.apps.nexuslauncher` at
08:02:54.527, before `OROM_ANDROID_READY` at 08:03:10.574. That exact record is
retained in `qa/fixtures/android937-launcher-anr.txt`, together with the artifact
identity and hash.

The test accepted two advancing startup diagnostics (physics 16→24, render 1→2),
then injected native MotionEvents. At 08:03:38 it correctly failed because both
independent gameplay touch owners were never observed within 15 seconds. A
nonuniform screenshot and advancing game simulation did not establish that
Android was delivering input to the game. The later Qsri fence message is not
used as an explanation for this observed modal interception.

## Bounded correction

`tools/android_foreground.py` now runs after cold startup and after the existing
Home/resume phase, before input or the corresponding evidence screenshot. It
saves actual `dumpsys window displays` and `dumpsys activity activities` output
and requires two successive observations with both the focused OROM window and
its resumed activity.

The display dump is deliberate: Android's
[DisplayContent implementation](https://android.googlesource.com/platform/frameworks/base/+/refs/heads/android13-release/services/core/java/com/android/server/wm/DisplayContent.java)
prints `mCurrentFocus`; a windows-only listing need not include those display
focus fields. The next emulator run preserves the complete actual outputs for
version-specific inspection.

Only a **currently focused** ANR whose exact package is
`com.google.android.apps.nexuslauncher`, while OROM is the resumed activity, can
trigger one `am force-stop` of that launcher package. Before that action the
helper preserves the blocked screenshot and logcat. It then requires OROM to
obtain real focus. It does not tap arbitrary dialogs, change ANR settings, clear
data, restart the game, or accept simulated touch results. A repeated launcher
failure, OROM ANR, unknown ANR, unresolved focus or missing resumed activity fails
the bounded gate. Historical hidden window records do not authorize an action.

All existing movement distance, independent pointers, third-touch jump,
release, camera, lifecycle, phone, permission and two-call PCM assertions remain
unchanged. The input observation deadline is unchanged. The correction is to the
disposable emulator's input precondition, not to gameplay acceptance or the
delivered ARM64 game's settings.

## Verification scope

Twelve Python regressions cover the captured launcher window token, exact package
matching, evidence-before-action order, one recovery only, OROM/unknown ANR
rejection, missing focus/resume, stale window history and a transient null focus.
These tests execute the helper's control flow with an explicit command fixture;
they do **not** claim that a new native Android run has passed. The next complete
Actions run must supply actual `foreground-cold/foreground.json`,
`foreground-return/foreground.json` and all unchanged downstream Android evidence.

```sh
python3 -m unittest discover -s tests -p test_android_foreground.py -v
python3 tools/android_foreground.py build/guest/foreground-cold
```

The second command requires the real disposable Android emulator and an already
running OROM instance. It is not available in the current local recovery shell,
which has no `adb`, emulator executable or `/dev/kvm`.
