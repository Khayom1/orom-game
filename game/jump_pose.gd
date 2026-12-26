extends RefCounted
const Timing=preload("res://game/people/locomotion_timing.gd")
const LimbIK=preload("res://game/limb_ik.gd")
## Original contact-driven jump pose. This changes only evaluated bone poses;
## the owning CharacterBody supplies all displacement, gravity and collision.
var phase:StringName=&"grounded"
var anticipation:=0.0
var air_weight:=0.0
var foot_lift:=0.0
var compression:=0.0
var balance_weight:=0.0
var landing_strength:=0.0
var _grounded:=true
var _air_time:=0.0
var _landing_time:=1.0
var _last_vertical:=0.0
var _launch_speed:=5.7
var _forward_ratio:=0.0
var _flight_progress:=0.0

func reset_to_support()->void:
	# Explicit seat/door change: a stale airborne/impact pose must not be
	# inherited by the seat or played back after getting out of a car.
	phase=&"grounded";anticipation=0.;air_weight=0.;foot_lift=0.;compression=0.
	balance_weight=0.;landing_strength=0.;_grounded=true;_air_time=0.
	_landing_time=1.;_last_vertical=0.;_forward_ratio=0.;_flight_progress=0.

func advance(delta:float,velocity:Vector3,grounded:bool,allowed:bool,preparation:float) -> void:
	delta=clampf(delta,0.0,.25)
	anticipation=clampf(preparation,0.0,1.0) if allowed and grounded else 0.0
	_forward_ratio=clampf(Vector2(velocity.x,velocity.z).length()/4.7,0.0,1.0)
	if not allowed:
		phase=&"grounded";_air_time=0;_landing_time=1;landing_strength=0
		air_weight=move_toward(air_weight,0.0,delta*12.0)
		foot_lift=move_toward(foot_lift,0.0,delta*2.0)
		compression=move_toward(compression,0.0,delta*1.8)
		balance_weight=0;_grounded=grounded;_last_vertical=velocity.y
		return
	if grounded:
		if not _grounded and _air_time>.05 and _last_vertical<-.75:
			_landing_time=0.0
			landing_strength=clampf((-_last_vertical-.75)/5.5,.12,1.0)
		_landing_time+=delta
		_air_time=0.0
		if anticipation>0.0:phase=&"anticipation"
		elif _landing_time<.30 and landing_strength>0.0:phase=&"landing"
		else:phase=&"grounded"
	else:
		if _grounded:
			_air_time=0.0
			_launch_speed=maxf(velocity.y,4.0)
		_air_time+=delta
		_landing_time=1.0
		landing_strength=0.0
		_flight_progress=clampf((1.0-velocity.y/_launch_speed)*.5,0.0,1.0)
		if _air_time<.08 and velocity.y>.75:phase=&"takeoff"
		elif velocity.y>.75:phase=&"rising"
		elif velocity.y>-.75:phase=&"apex"
		else:phase=&"falling"
	air_weight=move_toward(air_weight,0.0 if grounded else 1.0,delta*10.0)
	# Lift the feet through knee/hip flexion rather than twisting a calf around
	# an assumed local bone axis. Descending legs extend before real contact.
	var wanted_lift:=0.0
	if not grounded:
		wanted_lift=sin(_flight_progress*PI)*(.17+_forward_ratio*.045)*air_weight
		if velocity.y<-.75:wanted_lift*=smoothstep(-5.5,-.75,velocity.y)
	foot_lift=move_toward(foot_lift,wanted_lift,delta*2.0)
	var landing_bend:=0.0
	if grounded and _landing_time<.30:
		landing_bend=Timing.landing_envelope(_landing_time)*.15*landing_strength
	var wanted_compression:=maxf(anticipation*.115,landing_bend)
	compression=move_toward(compression,wanted_compression,delta*1.8)
	balance_weight=clampf(air_weight*.86+compression*2.0,0.0,.95)
	_grounded=grounded
	_last_vertical=velocity.y

func apply_legs(rig:Skeleton3D,bones:Dictionary) -> void:
	if air_weight<.001 and compression<.001 and foot_lift<.001:return
	var pelvis:int=bones.get("Pelvis",-1)
	if pelvis<0:return
	var targets:Dictionary={}
	for side:String in ["L","R"]:
		var index:int=bones.get(side+" Foot",-1)
		if index<0:continue
		var foot:=rig.get_bone_global_pose(index)
		var sign_x:=-1.0 if side=="R" else 1.0
		foot.origin.y+=foot_lift
		foot.origin.x+=sign_x*.012*air_weight
		foot.origin.z+=sign_x*.035*_forward_ratio*sin(_flight_progress*PI)*air_weight
		targets[side]=foot
	var hips:=rig.get_bone_global_pose(pelvis)
	hips.origin.y-=compression
	rig.set_bone_global_pose(pelvis,hips)
	var spine:int=bones.get("Spine",-1)
	if spine>=0:
		var torso:=rig.get_bone_global_pose(spine)
		var lean:=compression*1.25+air_weight*_forward_ratio*.085
		torso.basis=Basis(Vector3.RIGHT,lean)*torso.basis
		rig.set_bone_global_pose(spine,torso)
	for side:String in targets:LimbIK.solve_leg(rig,bones,side,targets[side])


func apply_balance(visual:Node3D,rig:Skeleton3D,bones:Dictionary) -> void:
	if balance_weight<.001:return
	for side:String in ["R","L"]:
		var sign_x:=-1.0 if side=="R" else 1.0
		var swing:=sin(_flight_progress*PI)*_forward_ratio*.07*sign_x
		var target:=visual.global_transform*Vector3(sign_x*.29,1.12+air_weight*.055-compression*.35,.24+swing)
		# Keep elbows below the shoulders. The previous generic side pole made
		# a raised, rigid wing pose while the legs remained nearly straight.
		visual._reach_hand(rig,bones,side,target,balance_weight,Vector3(sign_x*.22,-1.0,.20))

func diagnostics() -> Dictionary:
	return {"phase":str(phase),"air_time":_air_time,"air_weight":air_weight,"foot_lift":foot_lift,"compression":compression,"landing_strength":landing_strength,"anticipation":anticipation}
