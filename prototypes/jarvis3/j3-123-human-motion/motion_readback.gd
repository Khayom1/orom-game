extends RefCounted
## A new value for each advance(). Not a source of game authority or an action completion.
enum Stage { LOCOMOTION, TAKEOFF, AIR, LAND, LOWER, SEATED, RISE }
enum Outcome { NONE, ACCEPTED, DUPLICATE, UNSUPPORTED, AIRBORNE, BUSY, MOVING, SEAT_INVALID, WRONG_STAGE, TARGET_INVALID }
enum Mode { STAND, WALK, RUN, JUMP, SIT }
var frame_ok: bool = true
var frame_error: StringName = &""
var stage: Stage = Stage.LOCOMOTION
var mode: Mode = Mode.STAND
var outcome: Outcome = Outcome.NONE
var accepted_token: int = 0
var seen_token: int = 0
var stage_us: int = 0
var gait_phase_us: int = 0
var speed_visual_mps: float = 0.0
var sit_weight: float = 0.0
## Hint bits: 1 left sole, 2 right sole, 4 left palm, 8 right palm, 16 pelvis/seat.
var contacts: int = 0
var sole_left_local: Vector3
var sole_right_local: Vector3
var grip_left_local: Vector3
var grip_right_local: Vector3
var seat_contact_local: Vector3
enum Gesture { FREE, REACH, LIFT, HOLD, PHONE_UP, PHONE_HELD, PHONE_DOWN, RETURN }
var gesture: Gesture = Gesture.FREE
var gesture_us: int = 0
## Pose-presentation hints only. No object is moved or attached in a game by advance().
var grip_target_contact: bool = false
var held_preview: bool = false
