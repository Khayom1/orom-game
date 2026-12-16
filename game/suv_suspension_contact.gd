extends RefCounted
## A stationary, locally planar contact. No sampled-contact history, extra
## ray, wheel force when airborne, or spring force beyond the existing cap.
const MIN_NORMAL_PROJECTION := 0.50
const MAX_LENGTH_RATE := 4.5 # m/s; near-edge/custom faces cannot amplify a ray force.
const JOUNCE_START := 0.20 # m of measured compression; static SUV fronts sit near 0.15.
const JOUNCE_FULL := 0.36 # m; reserve remains before 0.46 m geometric maximum.
const EXTRA_COMPRESSION_DAMPING := 2800.0 # N·s/m; no elastic energy added.

static func stationary_load(compression: float, point_velocity: Vector3, up: Vector3, normal: Vector3,
		spring_rate: float, damping: float, load_limit: float) -> float:
	# At the current hit, differentiate n·(anchor - up*distance)=constant.
	# Point velocity includes angular motion of that point on the input ray.
	var projection := maxf(up.dot(normal), MIN_NORMAL_PROJECTION)
	var length_rate := clampf(point_velocity.dot(normal) / projection, -MAX_LENGTH_RATE, MAX_LENGTH_RATE)
	var compression_damping := EXTRA_COMPRESSION_DAMPING * smoothstep(JOUNCE_START, JOUNCE_FULL, compression) if length_rate < 0.0 else 0.0
	return clampf(compression * spring_rate - length_rate * (damping + compression_damping), 0.0, load_limit)
