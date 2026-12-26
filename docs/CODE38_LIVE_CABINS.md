# Live vehicle lights and instruments (Code38 candidate)

The eleven drivable fleet models retain their own source meshes. Near-detail
vehicle lights use source-specific lens masks or retained original lens
geometry: low/high beam, rear running lights and independent brake lights.
Headlights and instruments respond to runtime state rather than decorative
always-on materials. Near-tier cabin inserts bind to engine ignition,
speed, RPM, fuel and gear; far-tier instances release the extra cabin
geometry. The Corolla's original two red needles are separated before
cabin batching and bound to speed and RPM.

Native Godot 4.6.3 headless regression: fleet lamp checks 147/147,
live cabin checks 162/162. Export membership was regenerated and checked
(810 resources). These tests verify runtime bindings, geometry and state,
not rendered appearance, factory-calibrated instruments or physical Android
performance. Existing steering wheels that are fused into a cabin mesh
remain static unless independently separated and tested. No new APK or
main-branch change is included.
