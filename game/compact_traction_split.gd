extends RefCounted
## Bounded demand allocation over OROM's existing front-tyre force limits.
## Not a wheel-slip, gear, locker, brake, or suspension model.

const MAX_SPEED_MPS := 4.2
const MAX_STEER_RAD := 0.125
const MAX_YAW_RADPS := 0.32
const MAX_TRANSFER_FRACTION := 0.065
const RAMP_NEWTONS_PER_SECOND := 560.0
const MIN_USEFUL_HEADROOM_NEWTONS := 12.0

static func forward_window(force: float, speed: float, steer: float, yaw: float, brake: float, wetness: float) -> bool:
	return is_finite(force) and is_finite(speed) and is_finite(steer) and is_finite(yaw) \
		and is_finite(brake) and is_finite(wetness) and force > 0.0 and speed >= 0.0 \
		and speed < MAX_SPEED_MPS and absf(steer) < MAX_STEER_RAD and absf(yaw) < MAX_YAW_RADPS \
		and brake == 0.0 and wetness == 0.0

static func loose_pair(left: StringName, right: StringName) -> bool:
	# The surveyed map exposes gravel lanes and surrounding ground, not an
	# asphalt material. Sand, wood and water keep the original behaviour.
	return (left == &"gravel" and right in [&"gravel", &"ground"]) \
		or (right == &"gravel" and left == &"ground")

static func headroom(lateral: float, rolling: float, tire_limit: float) -> float:
	if not is_finite(lateral) or not is_finite(rolling) or not is_finite(tire_limit):
		return 0.0
	if tire_limit <= 200.0 or absf(lateral) >= tire_limit:
		return 0.0
	# Already in force units. A force circle with that same lateral demand
	# accepts sqrt(limit²-lateral²) longitudinal, not the entire radius.
	# In the unbraked solver long = requested drive - rolling resistance.
	var ratio := absf(lateral) / tire_limit
	var room := sqrt((1.0-ratio)*(1.0+ratio))*tire_limit+rolling
	return maxf(0.0,room) if is_finite(room) else 0.0

## Positive delta moves drive demand toward the left, negative to the right.
## Moving an unsupported wheel's surplus only while the opposite grounded
## tire actually has room keeps total requested drive and both caps intact.
static func bounded_bias(total: float, available: Vector2, previous: float,
		speed: float, steer: float, yaw: float, dt: float) -> float:
	if not is_finite(total) or total <= 0.0 or not available.is_finite() or not is_finite(previous) \
			or not is_finite(speed) or not is_finite(steer) or not is_finite(yaw) \
			or not is_finite(dt) or dt <= 0.0 or speed < 0.0 or speed >= MAX_SPEED_MPS \
			or absf(steer) >= MAX_STEER_RAD or absf(yaw) >= MAX_YAW_RADPS \
			or minf(available.x, available.y) <= 0.0:
		return 0.0
	var half := total * 0.5
	var left_spare := available.x - half
	var right_spare := available.y - half
	var cap := total * MAX_TRANSFER_FRACTION * (1.0 - smoothstep(2.8,MAX_SPEED_MPS,speed)) \
		* (1.0 - smoothstep(0.045,MAX_STEER_RAD,absf(steer))) \
		* (1.0 - smoothstep(0.12,MAX_YAW_RADPS,absf(yaw)))
	var target := 0.0
	if left_spare > MIN_USEFUL_HEADROOM_NEWTONS and right_spare < -MIN_USEFUL_HEADROOM_NEWTONS:
		target = minf(cap,minf(left_spare,-right_spare))
	elif right_spare > MIN_USEFUL_HEADROOM_NEWTONS and left_spare < -MIN_USEFUL_HEADROOM_NEWTONS:
		target = -minf(cap,minf(right_spare,-left_spare))
	if target == 0.0:
		return 0.0
	# Never leave stale demand directed toward a tire after its headroom
	# drops or the road changes side. Restore room immediately if needed;
	# new bias always ramps from a safe value.
	var start := clampf(previous,minf(0.0,target),maxf(0.0,target))
	if previous * target < 0.0:
		return 0.0
	return move_toward(start,target,RAMP_NEWTONS_PER_SECOND * minf(dt,0.025))
