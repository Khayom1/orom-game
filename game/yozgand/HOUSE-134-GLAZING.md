# Ёзғанд: daylight through the actual windows of house 134

The previous blue panes were opaque. The local house runtime now renders the original apertures as glazing, revealing the live original village from inside and the actual furnished room from outside. A subtle, non-emissive window-return tint shapes interior plaster and finishes during the day but does not brighten the night. No fake view texture, new lights, geometry, collision or changes to the stock environment. Source-only growth: 5,555 bytes.

Matched stock guest-room day/night, stair landing and exterior porch tested in the real game. Day views had four fewer visible draw submissions; night and all visible primitive counts stayed unchanged. The exterior control outside the glazed panes had no material change (p95 RGB delta zero). The targeted software Forward Mobile/Vulkan fixture rendered; this is not a shipping Android performance measurement.

`godot --headless --path . --fixed-fps 60 --script res://qa/yozgand_h134_glazing_test.gd`
