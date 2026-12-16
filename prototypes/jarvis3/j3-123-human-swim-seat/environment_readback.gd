extends RefCounted
enum Stage { IDLE, ENTER_WATER, SWIMMING, LEAVE_WATER, ENTER_SEAT, SEATED, EXIT_SEAT, FAULT_HOLD }
enum Result {
    NONE, ACCEPTED, INVALID_FRAME, STALE_SEQUENCE, DUPLICATE_TOKEN, WRONG_STAGE,
    STALE_GEOMETRY, INVALID_GEOMETRY, UNSAFE, OCCUPIED, REVISED, OWNER_REQUIRED
}
var stage: Stage = Stage.IDLE
var result: Result = Result.NONE
var fault: Result = Result.NONE
var sequence: int = 0
var seen_token: int = 0
var fixture_id: int = 0
var phase_us: int = 0
var stage_fraction: float = 0.0
## Local presentation facts; zeroed in FAULT_HOLD. No transitions/events are authoritative.
var contacts: int = 0
var hand_l: Vector3
var hand_r: Vector3
var sole_l: Vector3
var sole_r: Vector3
var pelvis_seat: Vector3
var head_look: Vector3
