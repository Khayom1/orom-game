extends RefCounted
## The distributed Rocketbox locomotion clips are in-place. Calibrate one
## visual cycle to planar travel using the mid-support toe-marker velocities
## of the imported clips; do not apply root motion, IK, or another floor ray.
static func playback_rate(clip: String, speed_mps: float, model: int, body_scale: float, fallback: float) -> float:
	if model < 1 or model > 6 or not is_finite(body_scale) or body_scale < .25 or body_scale > 2.0:
		return fallback
	# CharacterVisual.MODELS 1/3/5 share one stance trajectory family; 2/4/6
	# share the other. These numbers describe assets, not gender or identity.
	var family_a := model % 2 == 1
	var speed_at_one := 0.0
	match clip:
		"stroll": speed_at_one = .94 if family_a else .71
		"walk": speed_at_one = 1.25 if family_a else 1.02
		_: return fallback
	return clampf(speed_mps / (speed_at_one * body_scale), .10, 1.55)
