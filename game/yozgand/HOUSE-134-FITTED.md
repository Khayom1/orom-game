# Ёзғанд: furnished two-storey house 134

This is the existing active H18 in the private OROM visit, not a detached prototype. The change dresses the guest bench, patterned textile and flooring, fitted window surrounds, treads and nosing, preparation tray, and the household study area. Original map position, rooms, stairs, occupants, outside, collision and source binary stay unchanged. It adds one near batch of 1,194 triangles (34 m), without new image textures or light nodes.

Matched actual guest-room and upper landing views were captured using the stock first-person camera in the desktop engine. A separate targeted Godot Forward Mobile software run confirms rendering, not handset performance. The stock actor traversed 52 waypoints/186.85 m, with support for all 6,058 physics steps; all 197 hulls were unchanged.

`godot --headless --path . --fixed-fps 60 --script res://qa/yozgand_h134_live_walk.gd`
