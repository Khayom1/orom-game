# Code33: native rendering and bounded world traces

Base: f3bbb5aa4d268d22039e072ed7d2a973a8efb625. The launch project now
defaults to 1.0 render scale (rather than 0.85). The actual Code33 district
already explicitly set 1.0 when mounted. This is not a claim of a new 15%
gain in the already-native district.

Selecting the existing Android Ultra profile locks its authored LOD, shadow
reach/cascades and antialiasing against wall-clock pressure. Smaller profiles
keep their existing policies; crash recovery, manual selection and the existing
per-surface-size sample limit remain. This is a quality guarantee about what
the frame guard changes, not a frame-rate guarantee. There is no new button.

The existing Solo footprints and tire dust use the same 48- and 24-instance
pools, textures/shaders, opacity, lifetime, positions, sorting origin and cadences.
Previously each had a 132 m cube for its bounds. The renderer now sees the
conservative envelope of the actual marks. Footprint bounds enclose the four
sloped quad corners; dust bounds include drift, lift, maximum diagonal radius
and every camera orientation until expiry. Engine pass culling is independent
for the main/phone camera. Neither camera pauses or deletes trace state.
Appending stamps writes just new slots; expiry rewrites the shifted suffix,
while aging only updates fading custom data. There are no new lights or draws.

Reproduce the bounded native regression from this source tree:

    godot --headless --path . --script res://qa/panj_native_trace_bounds.gd

Observed Godot 4.8 stable: zero failures, 17,304 corners inside the computed
bounds; 13 of 24 camera headings rejected one test cluster that previously
survived; adding 36 marks wrote 36 transforms instead of 666. These fixture
counts are not frame times, whole-world draw counts, or a visual parity verdict.
The test uses the real production render-batch and frame-guard scripts, not a
simulated phone. The stock Ultra integration QA now asserts the revised policy.
Release packaging and sustained performance still require the release asset
bundle, pinned Godot 4.6.3 and physical Android profiling.
