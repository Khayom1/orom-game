extends RefCounted
## Values describe a host-approved *visual fixture*. No collision/mount/physics ownership.
enum Command { NONE, ENTER_WATER, EXIT_WATER, ENTER_SEAT, EXIT_SEAT, RESET_VISUAL }
enum Occupancy { EMPTY, THIS_PREVIEW, OTHER }
var sequence: int = 1
var delta_us: int = 10_000
var command: Command = Command.NONE
var token: int = 0
## A new snapshot with this same sequence must accompany each live overlay step.
var geometry_sequence: int = 0
var fixture_id: int = 0
var revision: int = 0
var water_safe: bool = false
var shore_clear: bool = false
var water_y: float = 0.0
var stroke_effort: float = 0.4
var stationary: bool = false
var door_clear: bool = false
var trajectory_clear: bool = false
var occupancy: Occupancy = Occupancy.EMPTY
var sill_top: Vector3 = Vector3.ZERO
var seat_surface: Vector3 = Vector3.ZERO
var footwell: Vector3 = Vector3.ZERO
var brace_grip: Vector3 = Vector3.ZERO
## Optional actor-local obstruction proxy for the sampled dry foot / pelvis route.
var has_blocker: bool = false
var blocker: AABB = AABB()
## Explicit host preparation after a hold. Reset is not an exit or spatial route.
var reset_clear: bool = false
