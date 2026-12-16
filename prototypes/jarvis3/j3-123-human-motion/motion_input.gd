extends RefCounted
## Typed offline adapter for a single actor. Host owns motion, ground sensing and seat approval.
enum Command { NONE, JUMP, SIT, STAND, SWIM, PHONE, VEHICLE, PICKUP, RELEASE }
var delta_us: int = 16_667
var speed_mps: float = 0.0
var grounded: bool = true
var command: Command = Command.NONE
## One positive strictly increasing token per command packet. Zero only for NONE.
var token: int = 0
## Use only an already validated static seat. Position is in this rig's local metric frame.
var has_seat: bool = false
var seat_local: Vector3 = Vector3.ZERO
## A permitted small prop's intended right-palm contact; not a prop ID.
var has_grip_target: bool = false
var grip_target_local: Vector3 = Vector3.ZERO
