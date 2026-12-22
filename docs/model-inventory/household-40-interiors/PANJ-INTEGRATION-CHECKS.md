# Panj: house and school integration checks

Evidence and acceptance checks only. No models, staff appointments, NPC route implementation, map changes, or measured performance in this document.

| House | Address | Current roster binding |
|---|---:|---|
| H01 | 121 | `home_01` |
| H02 | 122 | `home_02` |
| H18 | 134 | Not placed (`p018`) |
| H06 | 142 | `bog_home_03` |
| H07 | 143 | `cha_home_01` |
| H22 | 146 | `bog_infill_02` |

Use H18 as the first new-placement trial. It has no existing runtime home binding. For the other five, keep existing save/roster keys: address numbers are display identifiers, not replacement keys. A binding in the roster is not proof the corresponding house loads in every build. Confirm each key in the target scene, test save/reload before and after a visual swap, and prove gate-to-door and door-to-bedroom routes before migrating any active placement. H07 is Somon and Nigina’s `cha_home_01`, even though its future address is in Debland.

## Panj school

The [current playable school branch](https://github.com/Khayom1/orom-game/blob/jarvis3/orom-chashmasor-map-plan/assets/school/README.md) documents 12 double desks, or 24 seats total. The [planned shifts](panj-address-school-register.json) use all 24 seats each shift. They include 13 pupils commuting from Debland: seven in the morning and six in the afternoon. A player walk-in test is not an NPC attendance test. Five residents have a teaching role in the roster, including Gulnora; none is assigned here as staff.

1. Verify one pupil walks from their gate, enters, claims one free seat, then releases it on leaving. Verify a teacher can enter and reach the front of class separately; a teaching role alone is not a staffing assignment.
2. Exercise the shift boundary with a full morning roster. Seats must be released before the next class claims them; prove no duplicate occupancy or overflow. Allow time for pupils to exit and entrances to clear.
3. Once both village gates are placed in world coordinates, run the actual Debland-to-Panj journey in both shifts. Report walk time and reachable crossings; do not report the draft local distance as a verified commute.

## Mobile evidence

Record compressed package bytes, installed app plus game data bytes, and physical-device frame timing separately. Name the device and scenario. Desktop Godot checks are useful for iteration but do not stand in for a physical phone test. Visual review above 80/100 is distinct from all three measurements.
