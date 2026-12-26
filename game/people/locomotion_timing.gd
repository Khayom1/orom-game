extends RefCounted
## Presentation only. Keep scaled motion time separate from gameplay input,
## travel distance, capsule contacts and networking.

# Do not restart the gait loop for one stopped physics frame in a queue.
# The walk clock stops immediately at a real obstruction; idle can blend in
# after two or three displayed frames, with no marching against a wall.
const STOP_DWELL := .095
var stationary_time := 0.0
func resident_walk(speed:float, was_walking:bool, dt:float)->bool:
	if speed > (.075 if was_walking else .16):
		stationary_time=0.
		return true
	stationary_time+=maxf(0.,dt)
	return was_walking and stationary_time<STOP_DWELL

# Impact is caught quickly by the body; it takes more time to straighten.
# Ease has zero velocity at both ends so the planted ankle does not pop.
static func landing_envelope(seconds:float)->float:
	if seconds<=0. or seconds>=.30:return 0.
	if seconds<.080:return smoothstep(0.,.080,seconds)
	return 1.-smoothstep(.080,.30,seconds)
