# Code38 player performance feedback

The three-dot in-game menu contains a single "Нусхаи ташхис" button. No long diagnostic text appears on the menu or HUD. The top HUD displays a small noninteractive FPS label, updated at most twice per second, which disappears in the clean screenshot and map/menu views.

The local clipboard report is Tajik text. It reports the last complete three-second active-gameplay interval, mean/P95/longest engine-frame intervals, actual viewport draw calls/triangles/shadow calls, process and physics timing, viewport render CPU/GPU measurements where available, engine/video memory counters, OS model and RAM, native resolution and graphics setting. It never transmits data, records a unique device ID or claims unmeasured temperature. GPU time is for the district viewport, not the entirety of Android GPU usage; the suggested bottleneck is conditional, not a guaranteed diagnosis. A clipboard-unavailable device is reported honestly instead of pretending copy succeeded.

Native headless QA: 15/15 (actual Solo title, menu button, live FPS label, pause sample, no diagnostic text block, unavailable clipboard branch, clean view and session release). Godot headless cannot verify the physical Android clipboard or GPU timings; Android playback and paste remain device checks.
