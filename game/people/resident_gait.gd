extends RefCounted
## Art-space speed of the planted shoe in each shipped walk cycle (m/s,
## sampled across the low support phase). Multiply by the actor's scale.
## Different sized adults and pupils should not march at identical cadence.
const SUPPORT_SPEED:={
	"F01M01":1.40,"F01M02":1.40,"F01M03":1.11,
	"F01M04":.90,"F02M03":1.17,"F02M04":1.40
}
static func cadence(art:String,scale_factor:float,travel_speed:float)->float:
	return clampf(travel_speed/(float(SUPPORT_SPEED.get(art,1.20))*maxf(.20,scale_factor)),.12,2.0)

static func phase_of(ap:AnimationPlayer)->float:
	if not is_instance_valid(ap) or ap.current_animation.is_empty() or ap.current_animation_length<.001:return -1.
	return fposmod(ap.current_animation_position/ap.current_animation_length,1.)

static func resume(ap:AnimationPlayer,clip:String,phase:float)->void:
	if not ap.has_animation(clip):return
	var take:=ap.get_animation(clip)
	take.loop_mode=Animation.LOOP_LINEAR
	ap.play(clip,0.)
	ap.seek(fposmod(phase,1.)*take.length,true)
