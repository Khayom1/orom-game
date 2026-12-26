#!/usr/bin/env bash
set -euo pipefail
: "${GODOT:=godot}"
: "${OROM_MOTION_OUTPUT:?set to an empty absolute output directory}"
export OROM_MOTION_OUTPUT OROM_SOURCE_COMMIT="$(git rev-parse HEAD)"
# Keep any real user's save files private and untouched; only a fresh Solo start.
xdg="$(mktemp -d)"; export XDG_DATA_HOME="$xdg/data" XDG_CONFIG_HOME="$xdg/config" XDG_CACHE_HOME="$xdg/cache"
mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
# All pinned licensed assets must already be restored/imported for this checkout.
# Nonzero exits keep partial frames + failure report, never mark a partial take complete.
rc=0
if [[ "${1:-}" == --dry-motion ]]; then
  "$GODOT" --headless --fixed-fps 30 --path . --script res://qa/code38_panj_motion_capture.gd -- --dry-motion || rc=$?
else
  if [[ -n "${DISPLAY:-}" ]]; then launch=(); else launch=(xvfb-run -a -s "-screen 0 960x540x24"); fi
  "${launch[@]}" "$GODOT" --resolution 960x540 --rendering-method gl_compatibility --fixed-fps 30 --path . --script res://qa/code38_panj_motion_capture.gd || rc=$?
  if [[ "$rc" == 0 ]]; then
    ffmpeg -hide_banner -loglevel error -n -framerate 30 -i "$OROM_MOTION_OUTPUT/%05d.png" -an -c:v libx264 -pix_fmt yuv420p -crf 18 -movflags +faststart "$OROM_MOTION_OUTPUT/Panj-real-motion.mp4"
  fi
fi
exit "$rc"
