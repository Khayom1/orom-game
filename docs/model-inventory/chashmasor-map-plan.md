# Chashmasor: a map plan, not a new asset batch

This follow-on to the verified mobile-art branch uses the existing Chashmasor
district. It does not relocate or redraw a building or terrain mesh, regenerate
an art asset, register an actual service at an empty plot, or modify the physics,
NPC schedules, main scene, or release configuration.

In the phone's Maps app, **Нақша** opens a separate north-up plan. **Харита**
returns to the previous map, without losing its destination, centre or zoom.
The plan separates vehicle circulation from the pedestrian market spine,
identifies existing civic buildings, and shows current house parcels and gates.
The existing hospital/pharmacy/shop belong to the southern arrivals frontage;
the school and police reception sit on the existing civic crossing; the
garden, fountain and shelter belong to the north-side public space. The
existing visitor parking is shown without implying a newly staffed service.

| Reserve | World X/Z bounds (metres) | Current status |
|---|---|---|
| Small neighbourhood facility, west | X 232.0–239.1; Z 1516.8–1526.6 | Empty reserve, dashed mark; no building and no route |
| Compact housing, northeast | X 299.0–308.7; Z 1568.0–1578.0 | Empty reserve, dashed mark; no building and no route |

The main map now ends routes for the three houses and existing tea-house/
workshop at the actual garden gates, not the center of the buildings. These
waypoints use the same surveyed household anchors as the world.

## Verification

- Plan-authority checks measure terrain, road and occupancy clearances and
  sweep the four existing support paths with the game's capsule.
- Handset QA sends projected touch events through the actual phone component.
  The two reserves cannot become destinations; the existing hospital shortcut
  and saved navigation state still work.
- Stock production world: 84 civic routes / 321 edges retained, plus 36
  house/service routes / 127 collision-checked segments. The actual player
  walked through the market axis to the west house gate without a jump or wall
  contact.
- Native evidence uses Godot Mobile desktop Vulkan; it is not a phone-device
  benchmark. There are no new 3D assets or APK results in this branch.
