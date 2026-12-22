# Ёзғанд: house 121 and western orchard

House 121 is the actual mounted H01 in the private visit. This pass refines window fabric, plaster and timber, guest-room bedding, a small tea setting, and a school child's study corner. It reuses the existing H01 atlas and does not change room plans, fixtures with collision, the original GLB/TSCN or family assignments. The fixed picture comparison added one near-only draw and 826 visible primitives in desktop rendering.

The west landscape uses eleven authored trees in two existing zones: an outer windbreak and a rear-crop orchard. Coverage is local, species and exact individual placements are art choices, and the open gate is unchanged. Eight resident MultiMesh batches, shared near/far geometry, and no new textures or collisions.

```sh
godot --headless --path . --fixed-fps 60 --script res://qa/yozgand_h121_live_walk.gd
godot --headless --path . --fixed-fps 60 --script res://qa/yozgand_west_orchard_test.gd
```

Actual Godot test evidence and matched desktop scene frames measure separate dimensions. A single furnished house and a targeted landscape pass do not establish an overall art score or performance on a physical Android device.
