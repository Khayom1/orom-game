# LR-121 B · Native phone, first isolated slice

Standalone native Godot scene extending the J4-013 interaction prototype at
`4ff9ff051dfc1298461189c64bf312a0e61df82c`. It does not change the OROM game,
its phone classes, or its startup project. No stock simulation or external
service is invoked.

- Tajik home, four-item dock, media and tools folders, placeholder app screens,
  a Home button, and Back/Escape navigation. Back through an app/folder returns
  focus to its launcher. Closing quick settings returns to the invoking view
  and button.
- Native quick settings with a labelled 0–100 integer range, a distinct visible
  percentage, and two clearly labelled mock toggles. The changes are local to
  the scene instance and do not affect audio, notifications, or game motion.
- Typed in-memory preference fixture `{version: 1, volume: int, quiet: bool,
  reduce_motion: bool}`; unknown/missing fields, incompatible versions and
  bad types or ranges are rejected. There is no JSON adapter, save reader,
  migration, or write hook.
- Map, camera, messages, gallery, music, contacts, calls, weather and clock tiles
  are placeholders. They have no integration and request no permission or
  personal data. There is no microphone or LAN path.

## Reproduce

From the repository root, use Python 3 and a Godot 4 binary:

```sh
python3 tests/jarvis4/lr121-b-native-phone/run_headless.py --engine godot
sha256sum -c docs/evidence/jarvis4/lr121-b-native-phone/SHA256SUMS
```

For a target-engine run, pass the target executable with `--engine` and its
exact `--version` line with `--expect-version`. A version mismatch exits 2
before a scene test. The runner copies the standalone source and tests into
a disposable project with isolated XDG paths. It imports the project, boots
the declared main scene for four frames, and runs the GDScript assertions;
it does not import the OROM working tree.

This slice ran on **Godot 4.8.stable.official.6b1d9928d**, headless. Editor import,
exact project boot and **84 fixture assertions** passed. The assertions
covered both upper and lower volume values, denied transitions and invalid
preferences, actual native control wiring and focus/Escape, deferred detached
signal rejection, new-scene isolation, and presence of 12 Tajik-specific
characters in the engine theme font. The deliberately loosened version-model
negative control failed the fixture. These are native headless checks with
synthetic actions, not graphical, screen reader, handheld, or player acceptance.

The project targets documented [Godot 4.6 Control accessibility properties](https://docs.godotengine.org/en/4.6/classes/class_control.html)
and [native Slider](https://docs.godotengine.org/en/4.6/classes/class_slider.html).
The exact 4.6.3 build, target device, assistive technology, touch, measured
rendering/frame times, real app capabilities, and OROM integration are **not
verified**. Next: exact target-engine replay and independent review before
separately implementing bounded mock capture/gallery, map, communications and
remaining app contracts.
