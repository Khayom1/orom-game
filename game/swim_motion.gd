extends RefCounted
## Shared local-depth water locomotion for real CharacterBodies. It supplies
## smooth buoyant velocity and the matching capsule tilt, never body teleports.
const ENTER_DEPTH:=1.24
const EXIT_DEPTH:=1.03
const ENTER_IMMERSION:=.94
const EXIT_IMMERSION:=.66
const IDLE_DRAFT:=1.40
const MOVING_DRAFT:=1.07
const MAX_PITCH:=1.16
const HIP_HEIGHT:=.90
# Separate optional district dive. Old worlds never opt in.
const DIVE_ENTER_DEPTH:=1.63
const DIVE_KEEP_DEPTH:=1.49
const DIVE_DRAFT:=1.69
const DIVE_AIR_SECONDS:=6.
var dive_enabled:=false
var diving:=false
var dive_weight:=0.
var dive_air:=DIVE_AIR_SECONDS
var dive_head_under:=false
var active:=false
var in_water:=false
var depth:=0.0
var immersion:=0.0
var level:=-INF
var bed:=0.0
var weight:=0.0
var glide:=0.0
var pitch:=0.0
var entries:=0
var exits:=0
var _last_target:=0.0
var _target_rate:=0.0
var _target_valid:=false

func sample(surface:float,ground:float,feet:float) -> void:
	level=surface;bed=ground
	var finite:=is_finite(surface) and is_finite(ground) and is_finite(feet)
	depth=maxf(surface-ground,0.0) if finite else 0.0
	immersion=maxf(surface-feet,0.0) if finite else 0.0
	in_water=finite and depth>.08 and feet<surface+.10
	var before:=active
	# Separate enter/leave thresholds prevent repeated switching on a sloped
	# bank, small waves, or a feet support/contact that changes this frame.
	if active:active=finite and depth>EXIT_DEPTH and immersion>EXIT_IMMERSION
	else:active=finite and depth>=ENTER_DEPTH and immersion>=ENTER_IMMERSION
	if active and not before:entries+=1
	if before and not active:exits+=1
	if dive_enabled:
		if not active:reset_dive()
		elif diving and depth<DIVE_KEEP_DEPTH:diving=false

func dive_action() -> int:
	if not dive_enabled or not active:return 0
	if diving:return 2 # resurface
	return 1 if depth>=DIVE_ENTER_DEPTH and dive_air>=2. else 0

func toggle_dive() -> bool:
	var intent:=dive_action()
	if intent==0:return false
	diving=intent==1
	return true

func observe_dive_air(delta:float,eye_under:bool) -> void:
	if not dive_enabled:return
	dive_head_under=eye_under and (diving or dive_weight>.02)
	if dive_head_under and diving:
		dive_air=maxf(0.,dive_air-delta)
		if dive_air<=0.:diving=false # Safe recovery, never a damage rule.
	elif not dive_head_under and not diving:
		dive_air=move_toward(dive_air,DIVE_AIR_SECONDS,delta*3.)

func reset_dive() -> void:
	diving=false;dive_weight=0.;dive_air=DIVE_AIR_SECONDS;dive_head_under=false

func advance(delta:float,horizontal_speed:float) -> void:
	delta=clampf(delta,0.0,.25)
	weight=move_toward(weight,1.0 if active else 0.0,delta*2.8)
	var wanted:=smoothstep(.15,1.45,maxf(horizontal_speed,0.0)) if active else 0.0
	if dive_enabled:
		dive_weight=move_toward(dive_weight,1. if diving else 0.,delta*(2.2 if diving else 1.8))
		wanted=maxf(wanted,.83*dive_weight) # Stay prone even when the underwater stick is released.
	glide=lerpf(glide,wanted,1.0-exp(-delta*5.5))
	pitch=MAX_PITCH*weight*glide
	if active:
		var target:=float_target()
		_target_rate=clampf((target-_last_target)/maxf(delta,.001),-1.8,1.8) if _target_valid else 0.0
		_last_target=target;_target_valid=true
	else:
		_target_valid=false;_target_rate=0.0

func float_target() -> float:
	# The origin remains above the actual bed during entry/exit, making the
	# return to the ordinary upright capsule safe even on a rising bank.
	var draft:=lerpf(IDLE_DRAFT,MOVING_DRAFT,glide)
	if dive_enabled:draft=lerpf(draft,DIVE_DRAFT,dive_weight)
	return maxf(level-draft,bed+lerpf(.018,.065,dive_weight))

func buoyant_velocity(delta:float,feet:float,current:float) -> float:
	if not active:return current
	# A damped spring represents net buoyancy plus water drag. It acts on
	# velocity through CharacterBody's collision solver, not position.
	# Track the changing stroke draft as well as its height. Without bounded
	# target velocity, the torso pitches before buoyancy rises and briefly
	# puts the face underwater whenever an idle swimmer starts moving.
	var acceleration:=clampf((float_target()-feet)*24.0+(_target_rate-current)*9.0,-22.0,24.0)
	return current+acceleration*clampf(delta,0.0,.1)

func capsule_transform(height:float,heading:float) -> Transform3D:
	# An upright capsule is rotationally symmetric around Y. Canonicalize
	# only the exactly upright pose; every nonzero swim/transition tilt keeps
	# the original full matrix below, including arbitrarily small pitches.
	if pitch==0.0:
		return Transform3D(Basis.IDENTITY,Vector3(0,height*.5,0))
	var rotation:=Basis(Vector3.UP,heading+PI)*Basis(Vector3.RIGHT,pitch)
	var hips:=Vector3(0,HIP_HEIGHT,0)
	var center:=hips+Basis(Vector3.UP,heading+PI)*Basis(Vector3.RIGHT,pitch)*(Vector3(0,height*.5,0)-hips)
	return Transform3D(rotation,center)

func reset() -> void:
	active=false;in_water=false;depth=0;immersion=0;level=-INF
	weight=0;glide=0;pitch=0
	_target_valid=false;_target_rate=0
	reset_dive()

func diagnostics() -> Dictionary:
	return {"active":active,"in_water":in_water,"depth_m":depth,"immersion_m":immersion,"weight":weight,"glide":glide,"pitch_radians":pitch,"entries":entries,"exits":exits,"target_y":float_target() if active else 0.0}
