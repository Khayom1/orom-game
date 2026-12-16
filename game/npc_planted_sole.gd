extends RefCounted
## Optional presentation of a near, planted Rocketbox NPC shoe. Uses only the
## existing ankle ray's normal; the collision body and authored clip are owned
## elsewhere. The local support envelope covers the observed weighted sole
## vertices of all six stock NPC rigs in their original bind scale.
const SOLE_CENTER := Vector3(.096, .071, 0.0)
const SOLE_HALF := Vector3(.012, .151, .071)
const MAX_CORRECTION := .244 # radians; never force the ankle into a steep plane.
const MAX_ANKLE_TRIM := .028 # metres; never demand a second reach solver.
const WALK_A := [Vector2(.40, .65), Vector2(.08, .24)]
const WALK_B := [Vector2(.07, .23), Vector2(.43, .66)]
const STROLL_A := [Vector2(.45, .73), Vector2(.08, .32)]
const STROLL_B := [Vector2(.08, .27), Vector2(.48, .72)]

static func stance_weight(clip: String, phase: float, side: int, model: int) -> float:
	if model < 1 or model > 6:
		return 0.0
	if clip == "idle" or clip == "idle_breathe" or clip == "idle_look_around":
		return 1.0
	var band: Vector2
	var family_a := model % 2 == 1
	match clip:
		"walk": band = WALK_A[side] if family_a else WALK_B[side]
		"stroll": band = STROLL_A[side] if family_a else STROLL_B[side]
		_: return 0.0
	# Only the trusted middle of the authored stance, feathered inward.
	return smoothstep(band.x, band.x + .055, phase) * (1.0 - smoothstep(band.y - .055, band.y, phase))


static func fitted_basis(stock: Basis, rig_world: Basis, ground_up: Vector3, stance: float) -> Transform3D:
	# Flat, near-vertical, invalid and unsupported grounds leave the stock
	# solution byte-for-byte. World-up is the upright rule of these NPCs.
	var fallback := Transform3D(stock, Vector3.ZERO)
	if stance <= .001 or not ground_up.is_finite() or ground_up.y < .88 or ground_up.y > .998:
		return fallback
	var axis_scale := rig_world.x.length()
	if axis_scale < .25 or absf(rig_world.y.length() - axis_scale) > .015 or absf(rig_world.z.length() - axis_scale) > .015:
		return fallback
	var gravity_tilt := Vector2(ground_up.x, ground_up.z).length()
	var blend := stance * smoothstep(.063, .15, gravity_tilt) * (1.0 - smoothstep(.40, .475, gravity_tilt))
	if blend <= .001:
		return fallback
	var shoe_up := -(rig_world * stock).x.normalized()
	var axis := shoe_up.cross(ground_up)
	if shoe_up.dot(ground_up) < .68 or axis.length_squared() < .000025:
		return fallback
	var actual := atan2(axis.length(), shoe_up.dot(ground_up))
	var in_rig := rig_world.orthonormalized().transposed() * axis.normalized()
	var corrected := Basis(in_rig, minf(actual, MAX_CORRECTION) * blend) * stock
	var n := rig_world.transposed() * ground_up
	var old_lower := lower_projection(stock.transposed() * n)
	var new_lower := lower_projection(corrected.transposed() * n)
	var trim := (old_lower - new_lower) / ground_up.y
	# When the correction would lower a toe or heel, lift the IK target by
	# precisely that much or decline the fit. Never force the original
	# minimum normal clearance lower by chasing a nominal foot angle.
	if trim > MAX_ANKLE_TRIM:
		return fallback
	return Transform3D(corrected, Vector3(0, maxf(trim, -MAX_ANKLE_TRIM), 0))


static func lower_projection(foot_local_normal: Vector3) -> float:
	return SOLE_CENTER.dot(foot_local_normal) - SOLE_HALF.dot(foot_local_normal.abs())
