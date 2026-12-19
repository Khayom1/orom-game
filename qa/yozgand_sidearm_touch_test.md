# Stock touch regression: local handheld prop

This test opens the compiled game through its title, presses **Solo** using screen-touch
events on the **root** viewport, and waits for the full district and four-car fleet.
The tests drive the same native HUD tap/release path as a player. Use a disposable
profile; the script refuses to run on an existing profile. No account, microphone,
public server, Android device or signing key is required.

From the repository checkout, set `OROM_GODOT` to the Godot 4.6.3 executable and
`OROM_PACK` to an absolute path to the compiled resource pack containing this feature.
On Linux:

```sh
work="$(mktemp -d)"
XDG_DATA_HOME="$work/data" XDG_CACHE_HOME="$work/cache" "$OROM_GODOT" \
  --headless --fixed-fps 60 --main-pack "$OROM_PACK" \
  --script "$PWD/qa/yozgand_sidearm_touch_test.gd" -- --android-safe-profile
```

Success ends with `SOLO_ACCESSORY_QA N/N` and process exit 0. The network-isolation
check creates a loopback **local host** on port 27971 after leaving Solo; it does not
open or publish an Internet room. Test scope includes three landscape resolutions,
ordinary/canceled input, render-pose progression, conditional controls and camera
framing, repeated refill cycles, lifecycle, vehicle and phone interruptions. The
fixture uses an ordinary temporary scenery box and an existing opt-in yard article
to verify that an obstruction stops this game interaction. It changes no game assets.

For native rendered views in a second disposable profile, use the repository's pinned
software OpenGL wrapper (Godot 4.6.3 Linux x86_64). Images are printed as absolute
paths: `01-holstered.png`, `02-equipped.png`, and optional aim state `03-aimed.png`.

```sh
work="$(mktemp -d)"
XDG_DATA_HOME="$work/data" XDG_CACHE_HOME="$work/cache" LP_NUM_THREADS=2 \
  OROM_RENDER_TIMEOUT=360 OROM_GODOT="$OROM_GODOT" python3 tools/local_render.py \
  --fixed-fps 60 --main-pack "$OROM_PACK" \
  --script "$PWD/qa/yozgand_sidearm_touch_test.gd" -- --android-safe-profile --capture-only
```

Linux software-rendered images and engine-delivered touch/focus events do not measure
handset FPS, certify APK installation, or exercise physical Android backgrounding.
An Android-only WebRTC native extension may log as unavailable under Linux; this
suite uses the local backend only.
