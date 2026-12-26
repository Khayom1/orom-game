# VEYLROAD cinematic title refresh

The prior card-heavy home screen was rejected. This source refresh treats the
title as a cinematic full-screen entry instead of a command form. The general
visual reference is the official [Grand Theft Auto VI public artwork
presentation](https://www.rockstargames.com/VI/media/artwork-wallpapers);
VEYLROAD retains its original name, locations, source photographs, models,
native control layouts, and private optional user soundtrack. No Rockstar
logo, game artwork, audio, fonts or UI files are copied into the project.

- Actual project gameplay slides still crossfade full-screen. Two small static
  gradient textures improve text contrast while opening the main scenery.
- The wide home screen loses its enclosing card, border and large shadow.
  Native wordmark, short location line and warm coral accent anchor the left
  side. Secondary rows are simple and unobtrusive; selected actions remain
  large, legible and easy to touch. Compact pages retain a readable background.
- The real BMW is still a native 640 × 360, 12 Hz isolated showroom, not a
  substitute image or another game world. A soft canvas edge mask replaces its
  heavy box, without increasing renderer resolution or update rate.
- Fresh installations, Continue/New Game confirmation, Panj/Yozgand selection,
  friends/settings, actual loading stages and private music's 0.45-second
  handoff remain unchanged. The original square icon still identifies the
  Android app; package and save paths are unchanged.
- The native test exercises actual actions and hit geometry in 1560×720,
  1280×720, 960×480 and 390×700, including fresh and valid-save home states,
  scrolling the complete hit rectangles into view, and checking non-overlap.

Godot 4.6.3 headless: **177/177 menu checks**, four actual gameplay slides
loaded. This is native layout/input validation, not a rendered Android
screenshot or handset FPS certification. The shared preview is explicitly a
composition of the actual measured layout, captured background and separately
rendered original BMW asset, not an image read back from the current running
game. No new binary graphics are required by the refresh.
