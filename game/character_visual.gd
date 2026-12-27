extends Node3D
## Authored Rocketbox skin and motion. This node never changes the physics body.
## Call update_motion from the owning CharacterBody3D/NPC once per physics tick.

signal action_event(action: String, phase: String)

const PlayerSampling:=preload("res://game/people/player_texture_sampling.gd")
const JumpPose = preload("res://game/jump_pose.gd")
const SwimPose = preload("res://game/swim_pose.gd")
const CrouchMotion=preload("res://game/yozgand/crouch_motion.gd")
var jump_pose := JumpPose.new()
var swim_pose := SwimPose.new()
var _physical_swim_pose := Vector2(-1,-1)
var jump_preparation := 0.0
var jump_phase: StringName = &"grounded"

const MODELS: Array[String] = [
	"res://assets/characters/player.glb",
	"res://assets/characters/companion.glb",
	"res://assets/characters/visitor.glb",
	"res://assets/characters/manizha.glb",
	"res://assets/characters/kamol.glb",
	"res://assets/characters/nilufar.glb",
	"res://assets/characters/firuz.glb",
]
const LOOPING: Array[String] = ["idle", "idle_breathe", "idle_look_around", "walk", "stroll", "run", "sit_chair_idle", "talk", "listen", "phone_text", "phone_talk"]

var model_index: int = 0
var target_height: float = 1.74
var body: Node3D
var skeleton: Skeleton3D
var animator: AnimationPlayer
var arms: Node3D
var arms_skeleton: Skeleton3D
var arms_animator: AnimationPlayer
var ready_for_animation: bool = false
var active_clip: String = ""
var animation_clock: float = 0.0
var action_name: String = ""
var action_progress: float = 0.0
var _action_time: float = 0.0
var _action_duration: float = 0.0
var _event_sent: bool = false
var _first_person: bool = false
var _sitting: bool = false
# Playable cabin foot contacts are measured in chassis-local metres. This
# leaves the original torso/skin/socket/art intact and follows every roll.
var _cabin_torso:=Vector2.ZERO
var _cabin_foot_car: Node3D
var _cabin_foot_points: Array[Vector3] = []
var _cabin_toe_pitch:=0.
var _cabin_knee_bias:=Vector2.ZERO
var _carrying: bool = false
var _gaze_target: Vector3
var _has_gaze: bool = false
var _interaction_target: Vector3
var _has_interaction_target: bool = false
var _face_vehicle_handle: bool = false
var _idle_age: float = 0.0
var _idle_change: float = 6.4
var _idle_index: int = 0
var _blink_wait: float = 3.1
var _blink_phase: float = 1.0
var _bones: Dictionary = {}
var _arm_bones: Dictionary = {}
var _arm_pose_map: Array[int] = []
var _meshes: Array[MeshInstance3D] = []
var _blink_meshes: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
const PhoneModel = preload("res://game/phone_model.gd")
# Reserved view-only layers: the local player is tagged lazily by its district
# phone. NPCs and remote peers keep their ordinary world-render layer.
const LOCAL_PHONE_BODY_LAYER := 1 << 17
const LOCAL_PHONE_ARMS_LAYER := 1 << 18
var solo_punch_target := Vector3.ZERO
var solo_punch_basis := Basis.IDENTITY
var solo_punch_weight := 0.0 # Nonzero only during a local scenery gesture.
var solo_gesture_shape:=0. # Signed silhouette envelope; the controller owns duration.
var _gait_bank:=Vector2.ZERO
var _gait_last_speed:=0.
var accessory_contact: Callable # Optional author-provided wrist frame for a local held prop.
var held_pose_update: Callable
var phone_ear_pose_update: Callable
var _phone_ear_blend:=0.0
var _phone_target := Vector3.ZERO
var _phone_weight := 0.0
var _phone_desired := 0.0
var _phone_basis := Basis.IDENTITY
var _phone_camera_active := false
var _phone_view_layers := false
var _phone_relaxed_grip := false
var _drive_targets: Array[Vector3] = []
var _drive_weight := 0.0
var _drive_desired := 0.0
var _drive_is_steering := true
var _drive_spine_lean := 0.0
var _drive_wheel_frame := Transform3D.IDENTITY
var _drive_wrap_outer:=false
var _drive_rim := Vector2(.190,.020)
var _grip_strength := 0.72
var _grip_bases: Array[Basis] = []
var _swimming := false
var _swim_weight := 0.0
var _speech_energy := 0.0
var _mouth_meshes: Array[Dictionary] = []
# Opt-in district NPC overlays, evaluated on the regular animation LOD clock.
# They never displace a body, run animation events, buy items, or spawn props.
var _market_kind: StringName
var _market_target := Vector3.INF
var _market_age := 0.
var _market_layer := Vector4.ZERO # attention, inspection, reach, carried bag
var _market_aim := Vector3(-.19,1.10,.39)
var _market_look := Vector2.ZERO
var _market_receive := 0.
var _market_shift_phase := 0.
var _market_plants:Dictionary={}
var _market_step_age:=0.
var _market_stance:="L"
var _market_settling:=false
const MARKET_STEP_TIME:=.29
const ShoeHull=preload("res://game/people/sole_hulls.gd")
var _sole_sets:Dictionary={}
var _shoe_support:=preload("res://game/people/shoe_support.gd").new()
var _feet_offset := {"L":0.0,"R":0.0}
var _vertical_speed := 0.0
var _walk_crouch := 0.
var _pivot_active := false
var _pivot_rate := 0.0
var _pivot_age := 0.0
var _turn_anchors:Dictionary = {}
var _turn_corrections:Dictionary = {}
const PIVOT_START := 1.92 # 110°, the large reversal rather than an ordinary turn.
const PIVOT_MAX_RATE := 13.61 # 780°/s, at most 13° in one 60 Hz frame.
const PIVOT_ACCEL := 104.72 # 6,000°/s²; build into the turn, then settle.
# A gait can end with one shoe well behind the idle stance. Resolve the
# loaded foot first, then place it under the hips, rather than sliding two
# feet across the floor throughout the walk-to-idle crossfade.
var _brake_from:Dictionary={}
var _brake_load:="L"
var _brake_age:=0.
var _brake_origin:=Vector3.ZERO
var _brake_restart:=false
var _brake_dip:=0.
const BRAKE_RESTART_TIME:=.115
const BRAKE_CHANGEOVER:=.22
const BRAKE_SETTLED:=.49
const SOLE_MARKER := Vector3(.100,.063,0.)




func _ready() -> void:
	_rng.seed = 5419 + model_index * 817
	model_index = clampi(model_index, 0, MODELS.size() - 1)
	_blink_wait = _rng.randf_range(1.2, 5.5)
	_idle_change = _rng.randf_range(5.5, 12.0)
	_idle_index = model_index % 3
	animation_clock = _rng.randf_range(0.0, TAU)
	var scene := load(MODELS[model_index]) as PackedScene
	if scene == null:
		push_error("OROM: authored human asset unavailable: " + MODELS[model_index])
		return
	body = scene.instantiate() as Node3D
	body.name = "AuthoredBody"
	add_child(body)
	skeleton = _find_skeleton(body)
	animator = _find_animator(body)
	if skeleton == null or animator == null:
		push_error("OROM: human asset needs a skeleton and authored animation")
		return
	body.scale = Vector3.ONE * (target_height / 1.74)
	animator.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_configure_clips(animator)
	_cache_bones(skeleton, _bones)
	var player_view:=model_index==0 and not get_parent().has_meta(&"district_job")
	var player_materials:Dictionary={}
	for node in body.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if player_view:PlayerSampling.apply(mesh,player_materials)
		mesh.extra_cull_margin = 1.8
		_meshes.append(mesh)
		_cache_blinks(mesh)
		_cache_mouth(mesh)
	if player_view:
		var arm_scene := load("res://assets/characters/player_arms.glb") as PackedScene
		if arm_scene != null:
			arms = arm_scene.instantiate() as Node3D
			arms.name = "AuthoredFirstPersonArms"
			arms.scale = body.scale
			add_child(arms)
			arms_skeleton = _find_skeleton(arms)
			arms_animator = _find_animator(arms)
			if arms_animator != null:
				arms_animator.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
				_configure_clips(arms_animator)
			if arms_skeleton != null:
				_cache_bones(arms_skeleton, _arm_bones)
				for bone in range(arms_skeleton.get_bone_count()):
					_arm_pose_map.append(skeleton.find_bone(arms_skeleton.get_bone_name(bone)))
			for node in arms.find_children("*", "MeshInstance3D", true, false):
				var mesh := node as MeshInstance3D
				mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				PlayerSampling.apply(mesh,player_materials)
				mesh.extra_cull_margin = 1.8
			arms.visible = false
	for side:String in ["L","R"]:_sole_sets[side]=ShoeHull.markers(MODELS[model_index].get_file().get_basename(),side)
	ready_for_animation = true
	_play("idle", 0.0)
	animator.advance(0.0)
	if arms_animator != null:
		arms_animator.advance(0.0)


func _find_skeleton(node: Node) -> Skeleton3D:
	for child in node.find_children("*", "Skeleton3D", true, false):
		return child as Skeleton3D
	return null


func _find_animator(node: Node) -> AnimationPlayer:
	for child in node.find_children("*", "AnimationPlayer", true, false):
		return child as AnimationPlayer
	return null


func _configure_clips(player: AnimationPlayer) -> void:
	for clip in player.get_animation_list():
		var animation := player.get_animation(clip)
		animation.loop_mode = Animation.LOOP_LINEAR if clip in LOOPING else Animation.LOOP_NONE
	player.playback_default_blend_time = 0.24


func _cache_bones(rig: Skeleton3D, cache: Dictionary) -> void:
	for suffix in ["Pelvis", "Head", "Spine", "Spine1", "Spine2", "R UpperArm", "R Forearm", "R Hand", "L UpperArm", "L Forearm", "L Hand", "L Thigh", "L Calf", "L Foot", "R Thigh", "R Calf", "R Foot"]:
		cache[suffix] = rig.find_bone("Bip01 " + suffix)


func _cache_blinks(mesh: MeshInstance3D) -> void:
	if mesh.mesh == null:
		return
	var left: int = -1
	var right: int = -1
	for index in range(mesh.mesh.get_blend_shape_count()):
		var shape_name: String = mesh.mesh.get_blend_shape_name(index)
		if "EyeBlinkLeft" in shape_name:
			left = index
		elif "EyeBlinkRight" in shape_name:
			right = index
	if left >= 0 or right >= 0:
		_blink_meshes.append({"mesh": mesh, "left": left, "right": right})


func _cache_mouth(mesh: MeshInstance3D) -> void:
	if mesh.mesh == null: return
	for i in mesh.mesh.get_blend_shape_count():
		if "JawOpen" in mesh.mesh.get_blend_shape_name(i):
			_mouth_meshes.append({"mesh":mesh,"index":i})

func set_speech_energy(level: float) -> void:
	_speech_energy = clampf(level,0.0,1.0)

func configure_local_phone_views() -> bool:
	if _phone_view_layers:return true
	if arms_skeleton==null or _meshes.is_empty():return false
	for mesh in _meshes:mesh.layers=LOCAL_PHONE_BODY_LAYER
	for mesh:MeshInstance3D in arms.find_children("*","MeshInstance3D",true,false):
		mesh.layers=LOCAL_PHONE_ARMS_LAYER
	_phone_view_layers=true
	return true


# A selfie is seen by the handset lens, not by the player's normal eye
# camera. Keep the full authored body visible, even when returning from FP.
func set_phone_camera_active(active:bool, regular_first_person:bool) -> void:
	if _phone_camera_active==active:return
	_phone_camera_active=active
	set_first_person(regular_first_person and not active)

func phone_head_frame() -> Transform3D:
	var head:int=_bones.get("Head",-1)
	if head<0:return Transform3D(global_basis,global_position+Vector3.UP*1.59)
	var pose:Transform3D=skeleton.global_transform*skeleton.get_bone_global_pose(head)
	return Transform3D(pose.basis.orthonormalized(),pose.origin)


func set_phone_ear_blend(amount:float)->void:
	_phone_ear_blend=clampf(amount,0.,1.)


func set_phone_pose(target: Vector3, weight: float, grip_basis:=Basis.IDENTITY, relaxed_grip:=false) -> void:
	_phone_relaxed_grip=relaxed_grip
	_phone_target = target
	_phone_desired = clampf(weight,0.0,1.0)
	_phone_basis=grip_basis

func phone_contact_ready(target: Vector3, handset: Transform3D) -> bool:
	# Focus must not expose an authored texting palm while its contact blend is
	# still crossing the screen. This tests the evaluated rig, not a wall timer.
	if not ready_for_animation or _phone_weight<0.999 or _drive_weight>0.001:
		return false
	var hand:int=_bones.get("R Hand",-1)
	if hand<0 or not _bones.has("grip_R"):return false
	var wrist:=skeleton.global_transform*skeleton.get_bone_global_pose(hand).origin
	if wrist.distance_to(target)>.025:return false
	var inverse:=handset.affine_inverse()
	for finger:Dictionary in _bones.grip_R:
		var pose:=skeleton.get_bone_global_pose(int(finger.index))
		var at:=inverse*(skeleton.global_transform*(pose.origin+pose.basis.x*.010))
		# A lower-edge brace may sit at glass depth outside the screen.
		if at.z>-.003 and (not _phone_relaxed_grip or (absf(at.x)<PhoneModel.SCREEN.x*.5 and absf(at.y)<PhoneModel.SCREEN.y*.5)):
			return false
	return true



## Only district staff and shoppers opt in; the normal player/peer never calls this.
## A new *state*, not each director refresh, owns the single handover gesture.
func set_market_activity(kind:StringName, look_at_world:=Vector3.INF) -> void:
	if kind not in [&"browse",&"wait",&"offer",&"receive",&"carry_bag"]:kind=&""
	if kind!=_market_kind:
		_market_kind=kind
		_market_age=0.
		if not kind.is_empty() and not has_meta(&"market_phase_seeded"):
			_market_shift_phase=fposmod(global_position.x*.61+global_position.z*1.03,TAU)
			set_meta(&"market_phase_seeded",true)
	_market_target=look_at_world if look_at_world.is_finite() else Vector3.INF

func _market_update(delta:float, speed:float, can_pose:bool) -> void:
	if can_pose:_market_age+=delta
	var still:=1.0-smoothstep(.12,.52,speed) if can_pose else 0.
	var attention:=still if _market_kind in [&"browse",&"wait",&"offer",&"receive"] else 0.
	var browse:=still if _market_kind==&"browse" else 0.
	var exchange:=0.
	if _market_kind in [&"offer",&"receive"]:
		# Look and lean first, extend, hold for the other hand, then retract.
		var t:=_market_age-(.10 if _market_kind==&"receive" else .0)
		exchange=smoothstep(.14,.73,t)*(1.-smoothstep(1.30,1.97,t))*still
	var carry:=1. if can_pose and _market_kind==&"carry_bag" else .0
	var w:=1.-exp(-10.*delta)
	_market_layer=_market_layer.lerp(Vector4(attention,browse,exchange,carry),w)
	_market_receive=lerpf(_market_receive,1. if _market_kind==&"receive" else 0.,w)
	if _market_kind.is_empty() and _market_layer.length_squared()<.000001:
		_market_layer=Vector4.ZERO
		return
	var local:=to_local(_market_target) if _market_target.is_finite() else Vector3(-.16,1.10,.48)
	# Do not extend through the body to an unreachable point or an unseen stall.
	var aim:=Vector3(clampf(local.x,-.46,.22),clampf(local.y,.88,1.42),clampf(local.z,.11,.52))
	_market_aim=_market_aim.lerp(aim,1.-exp(-12.*delta))
	var scan:=sin(_market_shift_phase+animation_clock*.91)
	var yaw:=clampf(atan2(local.x,maxf(.16,local.z)),-.47,.47)
	var pitch:=clampf(atan2(1.57-local.y,maxf(.38,Vector2(local.x,local.z).length())),-.16,.31)
	_market_look=_market_look.lerp(Vector2(yaw+.065*scan*browse,pitch),1.-exp(-6.0*delta))

# Turn-in-place: alternate the loaded foot, and lift the lighter one instead
# of spinning two planted soles. Reuse the ordinary close-rig support rays.
func _market_turn_step(delta:float, turning:bool, permitted:bool)->void:
	if not permitted:
		_market_plants.clear();_market_step_age=0.;_market_settling=false
		return
	if _market_plants.is_empty():
		if not turning:return
		_market_stance="L"
		_market_step_age=0.
		for side:String in ["L","R"]:
			var id:int=_bones.get(side+" Foot",-1)
			if id<0:continue
			var foot:Transform3D=skeleton.global_transform*skeleton.get_bone_global_pose(id)
			_market_plants[side]=foot*SOLE_MARKER
	else:
		_market_settling=not turning
		_market_step_age+=delta
		if _market_step_age>=MARKET_STEP_TIME:
			if _market_settling:
				_market_plants.clear();_market_step_age=0.
				return
			_market_step_age=fmod(_market_step_age,MARKET_STEP_TIME)
			_market_stance="R" if _market_stance=="L" else "L"
			var id:int=_bones.get(_market_stance+" Foot",-1)
			if id>=0:
				var foot:Transform3D=skeleton.global_transform*skeleton.get_bone_global_pose(id)
				_market_plants[_market_stance]=foot*SOLE_MARKER

func _market_sole_step(side:String,foot:Transform3D,hit:Dictionary)->Vector3:
	if not _market_plants.has(side) or hit.is_empty() or (hit.normal as Vector3).y<.90:return Vector3.ZERO
	var sole:=skeleton.global_transform*(foot*SOLE_MARKER)
	if absf(sole.y-float(hit.position.y))>.15:return Vector3.ZERO
	var phase:=clampf(_market_step_age/MARKET_STEP_TIME,0,1)
	var horizontal:=(((_market_plants[side] as Vector3)-sole).slide(Vector3.UP)).limit_length(.13)
	if side==_market_stance:return horizontal*(1.-smoothstep(.45,1.,phase) if _market_settling else 1.)
	return horizontal*(1.-smoothstep(.0,.80,phase))+Vector3.UP*.066*pow(sin(phase*PI),2.)

func _market_apply(rig:Skeleton3D,bones:Dictionary) -> void:
	var w:=_market_layer
	var phase:=_market_shift_phase+animation_clock*.85
	var breath:=sin(phase)
	var head:int=bones.get("Head",-1)
	var spine:int=bones.get("Spine1",-1)
	if spine>=0 and w.x>.001:
		# Quiet upper-body counterbalance; keep the hips, foot raycasts, collision
		# capsule and authored locomotion underneath the gesture exactly intact.
		var chest:=rig.get_bone_global_pose(spine)
		var lean:=.035*w.x+.060*w.y+.06*w.z
		chest.basis=Basis(Vector3.BACK,breath*.033*w.x)*Basis(Vector3.RIGHT,lean)*chest.basis
		rig.set_bone_global_pose(spine,chest)
	if head>=0 and w.x>.001:
		var pose:=rig.get_bone_global_pose(head)
		pose.basis=Basis(Vector3.UP,_market_look.x*.71*w.x)*Basis(Vector3.RIGHT,_market_look.y*.62*w.x)*pose.basis
		rig.set_bone_global_pose(head,pose)
	var inspect:=w.y*(.24+.48*(.5+.5*sin(phase*1.32)))
	var reach:=maxf(w.z,inspect)
	if reach>.002:
		var inspection:=Vector3(-.24,1.07+.055*sin(phase*1.32),.224)
		var aim:=inspection.lerp(_market_aim,clampf(w.z/maxf(reach,.001),0.,1.))
		_reach_hand(rig,bones,"R",to_global(aim),reach,Vector3(-.75,-.55,.08))
		var palm:=global_basis*Basis(Vector3.BACK,Vector3.UP,Vector3.LEFT)
		_pose_hand_basis(rig,bones,"R",palm,reach*(.50+.21*_market_receive))
		_grip_fingers(rig,bones,"R",.32-.20*_market_receive,reach*.68)
	if w.w>.002:
		var carry:=Vector3(.32,.83,.045+.030*sin(phase*2.30))
		_reach_hand(rig,bones,"L",to_global(carry),.80*w.w,Vector3(.85,-.65,0))
		_grip_fingers(rig,bones,"L",.78,w.w)

func set_driving_pose(right: Vector3, left: Vector3, weight: float, grip_strength:=0.72, grip_bases: Array[Basis]=[], steering_support:=true, wheel_frame:=Transform3D.IDENTITY, wheel_rim:=Vector2(.190,.020), outer_wrap:=false) -> void:
	_drive_targets.assign([right,left])
	_drive_desired = clampf(weight,0.0,1.0)
	_drive_is_steering = steering_support
	_drive_wheel_frame = wheel_frame
	_drive_rim = wheel_rim
	_drive_wrap_outer=outer_wrap
	_grip_strength = clampf(grip_strength,0.0,1.0)
	_grip_bases.assign(grip_bases)

func set_jump_preparation(weight: float) -> void:
	jump_preparation = clampf(weight, 0.0, 1.0)

func set_crouch_walk_pose(weight:float)->void:
	_walk_crouch=weight

func set_swimming(active: bool) -> void:
	_swimming = active

func set_swim_motion(weight: float, glide: float) -> void:
	_physical_swim_pose = Vector2(clampf(weight,0,1),clampf(glide,0,1))

func head_position_world() -> Vector3:
	var head: int = _bones.get("Head",-1)
	return skeleton.global_transform*skeleton.get_bone_global_pose(head).origin if head>=0 else global_position+Vector3.UP*1.55


func set_first_person(enabled: bool) -> void:
	_first_person = enabled and arms != null
	for mesh in _meshes:
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if _first_person else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if arms != null:
		arms.visible = _first_person or (_phone_view_layers and _phone_camera_active)
		if arms.visible:
			if _first_person and arms_animator != null and animator != null:
				arms_animator.seek(animator.current_animation_position, true)
			_sync_first_person_arms()


func _sync_first_person_arms() -> void:
	if arms_skeleton==null:return
	for bone in range(_arm_pose_map.size()):
		if _arm_pose_map[bone]>=0:
			arms_skeleton.set_bone_pose(bone,skeleton.get_bone_pose(_arm_pose_map[bone]))


func set_carrying(enabled: bool) -> void:
	_carrying = enabled


func set_gaze_target(world_position: Vector3) -> void:
	_gaze_target = world_position
	_has_gaze = true


func clear_gaze_target() -> void:
	_has_gaze = false


func set_interaction_target(world_position: Vector3, face_vehicle_handle:=false) -> void:
	_interaction_target = world_position
	_has_interaction_target = true
	_face_vehicle_handle = face_vehicle_handle


func cancel_door_reach() -> void:
	if action_name != "door":
		return
	action_name = ""
	_action_time = 0.0
	_action_duration = 0.0
	action_progress = 0.0
	_event_sent = false
	_has_interaction_target = false
	_face_vehicle_handle = false


func play_action(action: String) -> void:
	if not ready_for_animation:
		return
	if action == "hold":
		set_carrying(true)
		return
	action_name = action
	_action_time = 0.0
	action_progress = 0.0
	_event_sent = false
	match action:
		"door":
			_action_duration = 0.73
		"pickup":
			_action_duration = 0.85
		"throw":
			_action_duration = 0.68
		"place":
			_action_duration = 0.8
		"touch":
			_action_duration = 1.15
		"greet", "wave":
			_play("wave", 0.18)
			_action_duration = minf(animator.current_animation_length, 3.0)
		"talk", "listen":
			_play(action, 0.35)
			_action_duration = 4.2 if action == "talk" else 3.4
		_:
			action_name = ""
			_action_duration = 0.0


func _play(clip: String, blend: float = 0.24, speed: float = 1.0) -> void:
	if not animator.has_animation(clip):
		clip = "walk" if clip == "run" else "idle"
	if active_clip != clip:
		active_clip = clip
		animator.play(clip, blend)
		if arms_animator != null:
			arms_animator.play(clip, blend)
	animator.speed_scale = speed
	if arms_animator != null:
		arms_animator.speed_scale = speed


# Measured with the shipped Rocketbox sole marker on the two district skins.
# One support phase is aligned between walk and stroll. The run clip begins
# on the opposite foot. Keep time on the incoming leg rather than resetting
# to its first frame every time a joystick hovers around a threshold.
func _play_ground_gait(speed:float)->void:
	var gait:="walk"
	if speed>(2.14 if active_clip=="run" else 2.38):gait="run"
	elif speed<(1.00 if active_clip=="stroll" else .82):gait="stroll"
	if not animator.has_animation(gait):
		gait="walk" if animator.has_animation("walk") else "idle"
	var calibrated:=.70 if gait=="stroll" else (2.94 if gait=="run" else .99)
	var cadence:=clampf(speed/(calibrated*maxf(body.scale.y,.1)),.18,2.40)
	var from:=active_clip
	var phase:=-1.
	if from!=gait and from in ["stroll","walk","run"] and animator.current_animation_length>.001:
		phase=animator.current_animation_position/animator.current_animation_length
		if (from=="run")!=(gait=="run"):phase+=.5
	_play(gait,.20,cadence)
	if phase>=0. and active_clip==gait:
		var at:=fposmod(phase,1.)*animator.get_animation(gait).length
		animator.seek(at,false)
		if arms_animator!=null and arms_animator.has_animation(gait):arms_animator.seek(at,false)

func _begin_brake_step()->void:
	var camera:=get_viewport().get_camera_3d()
	if camera!=null and camera.global_position.distance_squared_to(global_position)>196.:return
	var left:int=_bones.get("L Foot",-1)
	var right:int=_bones.get("R Foot",-1)
	if left<0 or right<0:return
	var l:=skeleton.global_transform*(skeleton.get_bone_global_pose(left)*SOLE_MARKER)
	var r:=skeleton.global_transform*(skeleton.get_bone_global_pose(right)*SOLE_MARKER)
	if absf(minf(l.y,r.y)-global_position.y-_shoe_support.lift)>.085:return
	_brake_from={"L":l,"R":r}
	_brake_origin=global_position
	_brake_restart=false
	_brake_dip=0.
	_brake_load="L" if l.y<=r.y else "R"
	_brake_age=0.

func _brake_weight_transfer(delta:float)->void:
	# A long stride cannot flatten the old shoe and keep a straight knee at
	# full standing height. Shift the skin pelvis down only by the reach it
	# actually lacks; the actor, camera, capsule and ankle targets stay put.
	var leg:=_brake_load
	var pelvis:int=_bones.get("Pelvis",-1)
	var thigh:int=_bones.get(leg+" Thigh",-1)
	var calf:int=_bones.get(leg+" Calf",-1)
	var foot:int=_bones.get(leg+" Foot",-1)
	if mini(mini(pelvis,thigh),mini(calf,foot))<0:return
	var desired:=0.
	if not _brake_restart:
		var basis:=skeleton.global_transform
		var h:Vector3=basis*skeleton.get_bone_global_pose(thigh).origin
		var k:Vector3=basis*skeleton.get_bone_global_pose(calf).origin
		var f:Transform3D=basis*skeleton.get_bone_global_pose(foot)
		var sole:=f*SOLE_MARKER
		var start:Vector3=_brake_from[leg]
		var phase:=smoothstep(BRAKE_CHANGEOVER,BRAKE_SETTLED,_brake_age)
		var to:=f.origin+(start-sole).slide(Vector3.UP)*(1.-phase)
		to.y+=(_brake_origin.y+_shoe_support.lift+.002-sole.y)*(1.-phase)
		var radius:=h.distance_to(k)+k.distance_to(f.origin)-.006
		var dxz:=Vector2(to.x-h.x,to.z-h.z).length_squared()
		var max_vertical:=sqrt(maxf(.001,radius*radius-dxz))
		desired=clampf(h.y-to.y-max_vertical,0.,.105)*(1.-phase)
	_brake_dip=move_toward(_brake_dip,desired,delta*(1.05 if desired>_brake_dip else .68))
	if _brake_dip>.0001:
		var p:=skeleton.get_bone_global_pose(pelvis)
		p.origin-=skeleton.global_basis.inverse()*(Vector3.UP*_brake_dip)
		skeleton.set_bone_global_pose(pelvis,p)

func _brake_sole_step(side:String,foot:Transform3D,hit:Dictionary,ground_offset:float)->Vector3:
	if hit.is_empty() or (hit.normal as Vector3).y<.88:return Vector3.ZERO
	var sole:=skeleton.global_transform*(foot*SOLE_MARKER)
	var start:Vector3=_brake_from[side]
	if _brake_restart:
		# Movement is immediate. Only the skin blends from its most recent
		# placement, so a quick joystick re-press cannot snap the knee/heel.
		var new_sole:=sole+Vector3.UP*ground_offset
		return (start-new_sole).limit_length(.38)*(1.-smoothstep(0.,BRAKE_RESTART_TIME,_brake_age))
	var loaded:=side==_brake_load
	var phase:=clampf((_brake_age-BRAKE_CHANGEOVER)/(BRAKE_SETTLED-BRAKE_CHANGEOVER),0.,1.) if loaded else clampf(_brake_age/BRAKE_CHANGEOVER,0.,1.)
	var mix_amount:=smoothstep(0.,1.,phase)
	var offset:=(start-sole).slide(Vector3.UP)
	var ground:float=hit.position.y
	if absf(ground-_brake_origin.y-_shoe_support.lift)>.12:return Vector3.ZERO
	# Arc vanishes at both contact points. Short/near-neutral stops need
	# no conspicuous stamp. A shoe already airborne can descend as authored.
	var distance:=offset.length()
	var rise:=clampf(distance*.30,0.,.063)*pow(sin(PI*phase),2.)
	var landed:=maxf(start.y,ground+.002)
	if loaded:landed=lerpf(landed,ground+.002,smoothstep(0.,.095,_brake_age))
	var target_y:float=lerpf(landed,maxf(ground+.002,sole.y+ground_offset+_brake_dip),mix_amount)+rise
	return offset.limit_length(.39)*(1.-mix_amount)+Vector3.UP*(target_y-sole.y-ground_offset)

func _release_pivot(keep_release:=false) -> void:
	_pivot_active = false
	_pivot_rate = 0.
	_pivot_age = 0.
	_turn_anchors.clear()
	if not keep_release:_turn_corrections.clear()

func _seed_turn_contacts() -> void:
	# Sample the last evaluated pose before the hips turn. Reuse the two
	# existing support rays below to verify each prospective contact.
	var view:=get_viewport().get_camera_3d()
	if view!=null and view.global_position.distance_squared_to(global_position)>196.:return
	for side:String in ["L","R"]:
		var id:int=_bones.get(side+" Foot",-1)
		if id<0:continue
		var pose:=skeleton.global_transform*skeleton.get_bone_global_pose(id)
		var sole:=pose*SOLE_MARKER
		if absf(sole.y-global_position.y-_shoe_support.lift)<.045 and -pose.basis.x.normalized().y>.85:
			_turn_anchors[side]=sole

func _turn_sole_correction(side:String,foot:Transform3D,hit:Dictionary,delta:float)->Vector3:
	var wanted:=Vector3.ZERO
	if _pivot_active and _pivot_age<=.31 and not hit.is_empty() and (hit.normal as Vector3).y>.88:
		var pose:=skeleton.global_transform*foot
		var sole:=pose*SOLE_MARKER
		var floor_y:float=(hit.position as Vector3).y
		var lift:=sole.y-floor_y
		var flat:float=-pose.basis.x.normalized().y
		# Both clips decide when each heel lands. A lifted or edge-on shoe
		# relinquishes its anchor rather than dragging through its swing.
		if lift>.082 or lift<-.067 or flat<.70:
			_turn_anchors.erase(side)
		elif lift<.032 and lift>-.045 and flat>.84 and not _turn_anchors.has(side):
			_turn_anchors[side]=Vector3(sole.x,floor_y,sole.z)
		if _turn_anchors.has(side):
			var anchor:Vector3=_turn_anchors[side]
			var offset:Vector3=(anchor-sole).slide(Vector3.UP)
			var height_match:=1.-smoothstep(.026,.070,absf(floor_y-anchor.y))
			var reach:=1.-smoothstep(.145,.235,offset.length())
			var contact:=1.-smoothstep(.042,.080,lift)
			var tail:=1.-smoothstep(.205,.305,_pivot_age)
			wanted=offset.limit_length(.15)*(height_match*reach*contact*tail)
	else:
		_turn_anchors.erase(side)
	var applied:Vector3=_turn_corrections.get(side,Vector3.ZERO)
	# Retract a plant slower than it loads. Otherwise letting go adds the
	# old IK offset to an already-moving shoe in a single fast frame.
	if applied.dot(wanted)<0.:wanted=Vector3.ZERO
	var rate:=1.0 if wanted.length_squared()<applied.length_squared() else 4.8
	applied=applied.move_toward(wanted,delta*rate)
	if not _pivot_active and applied.length_squared()<.000001:_turn_corrections.erase(side)
	else:_turn_corrections[side]=applied
	return applied

func _turn_skin(delta:float, desired:float, allow_pivot:bool) -> void:
	var error:=angle_difference(rotation.y,desired)
	if not allow_pivot:
		if _pivot_active or not _turn_corrections.is_empty():_release_pivot()
	elif _pivot_active or absf(error)>PIVOT_START:
		if not _pivot_active:
			_pivot_active=true
			_pivot_age=0.
			_seed_turn_contacts()
		# Avoid backing out of a committed first step when the input fluctuates
		# either side of the exact +PI/-PI antipode.
		if absf(error)>2.92 and absf(_pivot_rate)>.01:
			error=signf(_pivot_rate)*absf(error)
		var target_rate:=clampf(14.*error,-PIVOT_MAX_RATE,PIVOT_MAX_RATE)
		_pivot_rate=move_toward(_pivot_rate,target_rate,PIVOT_ACCEL*delta)
		var step:=_pivot_rate*delta
		if step*error<0.:step=0.
		rotation.y+=clampf(step,-absf(error),absf(error))
		_pivot_age+=delta
		if absf(angle_difference(rotation.y,desired))<.017:
			_release_pivot(true)
		return
	# Retain previous exact easing for eyes/held phone/swimming/vehicles, as
	# well as ordinary look/turn motion which never enters a pivot.
	rotation.y=lerp_angle(rotation.y,desired,1.-exp(-delta*13.))


func set_cabin_feet(car:Node3D,points:Array[Vector3],toe_pitch:=0.,knee_bias:=Vector2.ZERO,torso:=Vector2.ZERO)->void:
	_cabin_torso=torso
	_cabin_foot_car=car
	_cabin_toe_pitch=clampf(toe_pitch,-.25,.55)
	_cabin_knee_bias=knee_bias.clamp(Vector2(-1.,-1.),Vector2(1.,1.))
	_cabin_foot_points=points.duplicate()
	if _sitting and ready_for_animation:_apply_cabin_feet()

func clear_cabin_feet()->void:
	_cabin_torso=Vector2.ZERO
	_cabin_foot_car=null
	_cabin_foot_points.clear()
	_cabin_toe_pitch=0.
	_cabin_knee_bias=Vector2.ZERO

func _fit_driver_spine(rig:Skeleton3D,bones:Dictionary)->void:
	if _cabin_torso==Vector2.ZERO or not is_instance_valid(_cabin_foot_car):return
	# Rotate around the actual back/shoulder joints, in car space. Keep hip,
	# leg lengths and head/neck scale intact; palms are solved afterwards.
	var axis:Vector3=(rig.global_basis.inverse()*_cabin_foot_car.global_basis.x).normalized()
	for i:int in 2:
		var bone:int=bones.get("Spine" if i==0 else "Spine2",-1)
		if bone<0:continue
		var pose:=rig.get_bone_global_pose(bone)
		pose.basis=Basis(axis,_cabin_torso[i])*pose.basis
		rig.set_bone_global_pose(bone,pose)

func _apply_cabin_feet()->void:
	if not is_instance_valid(_cabin_foot_car) or _cabin_foot_points.size()!=2:return
	# Foot-local +X points down, +Y points toward the toe. Measure the
	# original heel/ball skin anchors; never translate a skinned foot away
	# from its calf. The two-link solve keeps both bone lengths intact.
	var chassis:Transform3D=_cabin_foot_car.global_transform
	var to_rig:=skeleton.global_transform.affine_inverse()
	var foot_local_basis:=Basis(Vector3.RIGHT,_cabin_toe_pitch)*Basis(Vector3.DOWN,Vector3.FORWARD,Vector3.RIGHT)
	var foot_world_basis:=chassis.basis.orthonormalized()*foot_local_basis
	var target_basis: Basis=(to_rig.basis*foot_world_basis).orthonormalized()
	for i:int in 2:
		# Select a plausible knee bend direction in the actual footwell,
		# rather than folding the knee into the steering rim or console.
		var pole_local:=Vector3.FORWARD+Vector3.UP*.35+Vector3.RIGHT*_cabin_knee_bias[i]
		var pole:Vector3=(to_rig.basis*chassis.basis*pole_local).normalized()
		var side:String=["L","R"][i]
		var upper:int=_bones.get(side+" Thigh",-1)
		var lower:int=_bones.get(side+" Calf",-1)
		var foot_id:int=_bones.get(side+" Foot",-1)
		if upper<0 or lower<0 or foot_id<0:continue
		var ankle_at:Vector3=_cabin_foot_points[i]
		var sole_depth:=.103
		for marker:Vector3 in _sole_sets.get(side,[]):sole_depth=maxf(sole_depth,-(foot_local_basis*marker).y)
		ankle_at.y+=sole_depth*target_height/1.74+.016
		var wanted:Vector3=to_rig*(chassis*ankle_at)
		var hip:=skeleton.get_bone_global_pose(upper)
		var knee:=skeleton.get_bone_global_pose(lower)
		var foot:=skeleton.get_bone_global_pose(foot_id)
		var a:=hip.origin.distance_to(knee.origin)
		var b:=knee.origin.distance_to(foot.origin)
		var offset:=wanted-hip.origin
		if a<.05 or b<.05 or offset.length_squared()<.0001:continue
		var direction:=offset.normalized()
		var reach:=clampf(offset.length(),absf(a-b)+.002,a+b-.002)
		var aim:=hip.origin+direction*reach
		var bend:=pole-direction*pole.dot(direction)
		if bend.length_squared()<.00001:bend=(knee.origin-hip.origin).slide(direction)
		if bend.length_squared()<.00001:continue
		var along:float=(a*a-b*b+reach*reach)/(2.*reach)
		var knee_goal:=hip.origin+direction*along+bend.normalized()*sqrt(maxf(a*a-along*along,0.))
		hip.basis=Basis(Quaternion((knee.origin-hip.origin).normalized(),(knee_goal-hip.origin).normalized()))*hip.basis
		skeleton.set_bone_global_pose(upper,hip)
		knee=skeleton.get_bone_global_pose(lower)
		foot=skeleton.get_bone_global_pose(foot_id)
		knee.basis=Basis(Quaternion((foot.origin-knee.origin).normalized(),(aim-knee.origin).normalized()))*knee.basis
		skeleton.set_bone_global_pose(lower,knee)
		foot=skeleton.get_bone_global_pose(foot_id)
		foot.basis=target_basis
		skeleton.set_bone_global_pose(foot_id,foot)

func set_instant_vehicle_pose(seated: bool, hold_pose := false) -> void:
	# A district car seat is a pose, not the on-foot chair entry action.
	# Synchronize the flag before update_motion so it cannot enqueue that clip.
	_sitting = seated
	action_name = ""
	_action_time = 0.0
	_action_duration = 0.0
	action_progress = 0.0
	_event_sent = false
	_has_interaction_target = false
	_face_vehicle_handle = false
	_drive_weight = 0.0
	_drive_desired = 0.0
	if not ready_for_animation:
		return
	active_clip=""
	_play("sit_chair_idle" if seated else "idle", 0.0)
	animator.seek(0.0,true)
	if arms_animator != null:
		arms_animator.seek(0.0,true)
	if seated:
		_fit_driver_spine(skeleton,_bones)
		_apply_cabin_feet()
	else:clear_cabin_feet()
	if hold_pose:
		animator.pause()
		if arms_animator != null:
			arms_animator.pause()


func update_motion(delta: float, velocity: Vector3, sitting: bool, in_water: bool,
		on_floor: bool, yaw: float, first_person: bool, exertion: float = 0.0) -> void:
	if not ready_for_animation:
		return
	delta = clampf(delta, 0.0, 0.25)
	var contact_action: String = ""
	var finished_action: String = ""
	animation_clock += delta
	var free_stance:=not sitting and not in_water and not _swimming and _drive_weight<.001
	var surface_lift:=_shoe_support.root_lift(self,delta,on_floor and free_stance,not free_stance)
	_vertical_speed = velocity.y
	swim_pose.advance(delta,_swimming,velocity,_physical_swim_pose)
	_physical_swim_pose = Vector2(-1,-1)
	_swim_weight = swim_pose.weight
	swim_pose.apply_body(self)
	# SwimPose owns the authored body/arms origins, even when its weight is
	# zero on dry land. Compose AFTER that writer; do not overwrite it.
	body.position.y+=surface_lift
	if arms!=null:arms.position.y+=surface_lift
	jump_pose.advance(delta, velocity, on_floor, not sitting and _swim_weight<.01, jump_preparation)
	jump_phase = jump_pose.phase
	_drive_weight = move_toward(_drive_weight,_drive_desired,delta*4.8)
	var allow_pivot:=on_floor and not sitting and not in_water and not _swimming and jump_phase==&"grounded" and _swim_weight<.001
	allow_pivot=allow_pivot and not first_person and not _phone_camera_active and _walk_crouch<.01 and not _carrying
	allow_pivot=allow_pivot and _phone_weight<.001 and _phone_desired<.001 and not held_pose_update.is_valid() and not phone_ear_pose_update.is_valid()
	allow_pivot=allow_pivot and _drive_weight<.001 and action_name.is_empty() and not _has_interaction_target
	# For reduced cadence far away, skip procedural pivots: one update can
	# span several physics frames and its old foot is unsuitable as a plant.
	var market_overlay:=not _market_kind.is_empty() or _market_layer!=Vector4.ZERO
	var market_eligible:=allow_pivot and action_name.is_empty() and not _has_interaction_target
	if market_overlay:
		_market_update(delta,Vector2(velocity.x,velocity.z).length(),market_eligible)
	var yaw_before:=rotation.y
	var market_turn:=false
	if market_overlay and market_eligible and _market_target.is_finite() and _market_layer.x>.1:
		# Finish braking before turning towards the counter/partner. Rotate the
		# skin only, at an ordinary standing cadence; no root-motion teleport.
		var d:=_market_target-global_position
		if Vector2(d.x,d.z).length_squared()>.005:
			var towards:=atan2(d.x,d.z)
			var blend:=smoothstep(.1,.85,_market_layer.x)
			var wanted:=lerp_angle(yaw+PI,towards,blend)
			var turn:=angle_difference(rotation.y,wanted)
			market_turn=absf(turn)>.20 and _market_layer.x>.5
			rotation.y+=clampf(turn,-2.2*delta,2.2*delta)
			if _pivot_active or not _turn_corrections.is_empty():_release_pivot()
		else:_turn_skin(delta,yaw+PI,allow_pivot and delta<=.044)
	else:
		var desired_yaw:=yaw+PI
		if _face_vehicle_handle and _has_interaction_target and action_name=="door":
			var handle_direction:=_interaction_target-global_position
			if Vector2(handle_direction.x,handle_direction.z).length_squared()>.001:
				desired_yaw=atan2(handle_direction.x,handle_direction.z)
		_turn_skin(delta,desired_yaw,allow_pivot and delta<=.044)
	if market_overlay or not _market_plants.is_empty():
		_market_turn_step(delta,market_turn,market_eligible and delta<=.045 and Vector2(velocity.x,velocity.z).length()<.12)
	# The player's handset uses this already evaluated body heading and updates
	# its world target before this same skin solve. NPC prop blending is retained.
	if held_pose_update.is_valid():held_pose_update.call(delta)
	_phone_weight = _phone_desired if held_pose_update.is_valid() else move_toward(_phone_weight,_phone_desired,delta*4.8)
	var arms_only:=first_person and not _phone_camera_active
	if arms_only != _first_person:
		set_first_person(arms_only)
	var speed: float = Vector2(velocity.x, velocity.z).length()
	# Authored loops remain authoritative. Add a smooth upper-body lag
	# on braking/turning so the person does not pivot like a single board.
	# No camera, contact, capsule, held-object or root motion is displaced.
	var dynamic_ok:=allow_pivot and not market_overlay and not accessory_contact.is_valid() and solo_punch_weight<.001 and delta>0. and delta<=.045
	if dynamic_ok:
		var accel:=clampf((speed-_gait_last_speed)/delta,-6.,6.)
		var turn_rate:=clampf(angle_difference(yaw_before,rotation.y)/delta,-4.,4.)
		var wanted:=Vector2(accel*.012,turn_rate*.024*smoothstep(.20,1.2,speed))
		_gait_bank=_gait_bank.lerp(wanted,1.-exp(-10.*delta))
	else:_gait_bank=Vector2.ZERO
	_gait_last_speed=speed
	var last_gait:=active_clip=="walk" or active_clip=="run" or active_clip=="stroll"
	var free_ground_gait:=not in_water and _walk_crouch<.01 and _phone_weight<.01 and _drive_weight<.01
	# Input always wins: standing/moving cancels an autonomous gesture immediately.
	if speed > 0.25 and action_name in ["greet", "wave", "talk", "listen", "yawn"]:
		action_name = ""
		_action_time = 0.0
	if speed > 0.25 and not sitting and action_name == "sit_transition":
		action_name = ""
	if sitting != _sitting:
		_sitting = sitting
		_play("sit_down_chair" if sitting else "stand_up_chair", 0.22, 1.35)
		action_name = "sit_transition"
		_action_duration = animator.current_animation_length / 1.35
		_action_time = 0.0
	if action_name != "":
		_action_time += delta
		action_progress = clampf(_action_time / maxf(_action_duration, 0.01), 0.0, 1.0)
		if not _event_sent and action_progress >= 0.58:
			_event_sent = true
			if action_name == "pickup":
				_carrying = true
			elif action_name in ["throw", "place"]:
				_carrying = false
			contact_action = action_name
		if _action_time >= _action_duration:
			finished_action = action_name
			action_name = ""
			_has_interaction_target = false
			_face_vehicle_handle = false
	if action_name == "" or action_name in ["pickup", "throw", "place", "touch"]:
		if sitting:
			_play("sit_chair_idle", 0.32)
		elif _swimming or _swim_weight>.12:
			_play("idle_breathe",0.35)
		elif not on_floor:
			_play("idle",0.16)
		elif _phone_weight > 0.2 and speed < 0.1:
			_play("idle_breathe" if _phone_ear_blend>.02 else "phone_text",0.3)
		elif speed>(.08 if active_clip in ["stroll","walk","run"] else .12) and free_ground_gait:
			_play_ground_gait(speed)
			_idle_age=0.
		elif not free_ground_gait and speed > 2.7 and not in_water:
			_play("run", 0.18, clampf(speed / 3.3, 0.85, 1.45))
		elif not free_ground_gait and speed > 0.10:
			_play("stroll" if speed < 0.9 else "walk", 0.22, clampf(speed / 1.4, 0.55, 1.55))
			_idle_age = 0.0
		else:
			_idle_age += delta
			if _idle_age > _idle_change:
				_idle_age = 0.0
				_idle_index = (_idle_index + _rng.randi_range(1, 2)) % 3
				_idle_change = _rng.randf_range(5.5, 12.0)
			var idle_clips: Array[String] = ["idle", "idle_breathe", "idle_look_around"]
			_play(idle_clips[_idle_index], 0.65, 1.0 + clampf(exertion, 0.0, 1.0) * 0.25)
	# Only unencumbered near, grounded, low-speed bodies. The capsule and
	# upper-body animation never change. No new raycasts or extra nodes.
	var brake_ok:=allow_pivot and not _pivot_active and not market_overlay and delta<=.045
	if not _brake_from.is_empty():
		_brake_age+=delta
		if not brake_ok or _brake_age>=(BRAKE_RESTART_TIME if _brake_restart else BRAKE_SETTLED) or _brake_origin.distance_squared_to(global_position)>(.81 if _brake_restart else .0144):
			_brake_from.clear()
		elif not _brake_restart and speed>=.12:
			_brake_restart=true
			_brake_age=0.
			_brake_origin=global_position
			for side:String in ["L","R"]:
				var id:int=_bones[side+" Foot"]
				_brake_from[side]=skeleton.global_transform*(skeleton.get_bone_global_pose(id)*SOLE_MARKER)
	elif brake_ok and speed<.12 and last_gait and active_clip.begins_with("idle"):
		_begin_brake_step()
	# Reset additive IK/gaze before sampling the next authored pose.
	skeleton.reset_bone_poses()
	animator.advance(delta)
	jump_pose.apply_legs(skeleton, _bones)
	swim_pose.apply_legs(skeleton,_bones)
	_apply_additive(skeleton, _bones, delta, sitting, on_floor, exertion)
	if market_overlay and market_eligible and _market_layer!=Vector4.ZERO:_market_apply(skeleton,_bones)
	if not _brake_from.is_empty():_brake_weight_transfer(delta)
	if on_floor and not sitting and _swim_weight < 0.01 and not _has_interaction_target:
		_ground_feet(delta,free_ground_gait and active_clip in ["walk","run","stroll"] and action_name.is_empty())
	if _walk_crouch>0.:CrouchMotion.apply_pose(self,skeleton,_bones,_walk_crouch)
	if sitting:_apply_cabin_feet()
	if _first_person or (_phone_view_layers and _phone_camera_active):
		_sync_first_person_arms()
	_tick_blink(delta)
	# Observers attach/release physics objects using this tick's evaluated hand,
	# including the FP skin. Finished state is cleared before callbacks run, so
	# an observer may safely start another action without it being overwritten.
	if not contact_action.is_empty():
		action_event.emit(contact_action, "contact")
	if not finished_action.is_empty():
		action_event.emit(finished_action, "finished")


func _tick_blink(delta: float) -> void:
	_blink_wait -= delta
	if _blink_wait <= 0.0:
		_blink_phase = 0.0
		_blink_wait = _rng.randf_range(2.7, 6.8)
	_blink_phase = minf(_blink_phase + delta / 0.17, 1.0)
	var close: float = sin(_blink_phase * PI) if _blink_phase<1.0 else 0.0
	for item in _mouth_meshes:
		var mouth := item.mesh as MeshInstance3D
		var current := mouth.get_blend_shape_value(item.index)
		var goal:=_speech_energy*.66
		if current!=goal:
			var v:=lerpf(current,goal,1.0-exp(-delta*19.0))
			mouth.set_blend_shape_value(item.index,goal if absf(v-goal)<.000001 else v)
	for item in _blink_meshes:
		var mesh := item["mesh"] as MeshInstance3D
		if item["left"] >= 0 and mesh.get_blend_shape_value(item["left"])!=close:
			mesh.set_blend_shape_value(int(item["left"]), close)
		if item["right"] >= 0 and mesh.get_blend_shape_value(item["right"])!=close*.97:
			mesh.set_blend_shape_value(int(item["right"]), close * 0.97)


func _apply_additive(rig: Skeleton3D, bones: Dictionary, delta: float,
		sitting: bool, grounded: bool, exertion: float) -> void:
	var head: int = int(bones.get("Head", -1))
	if head >= 0 and _has_gaze and not _first_person and _swim_weight<.2:
		var head_pose: Transform3D = rig.get_bone_global_pose(head)
		var target: Vector3 = rig.to_local(_gaze_target) - head_pose.origin
		if target.length_squared() > 0.001:
			var turn: float = clampf(atan2(target.x, target.z), -0.5, 0.5)
			var tilt: float = clampf(atan2(target.y, Vector2(target.x, target.z).length()), -0.24, 0.24)
			var free_attention:=1.-_market_layer.x
			head_pose.basis = Basis(Vector3.UP, turn * 0.55 * free_attention) * Basis(Vector3.RIGHT, -tilt * 0.6 * free_attention) * head_pose.basis
			rig.set_bone_global_pose(head, head_pose)
	var chest: int = int(bones.get("Spine2", -1))
	if chest >= 0:
		var breath: float = sin(animation_clock * (1.6 + exertion * 1.6)) * (0.0025 + exertion * 0.004)
		rig.set_bone_pose_scale(chest, Vector3(1.0, 1.0 + breath, 1.0 + breath))
	if chest>=0 and _gait_bank.length_squared()>.000006:
		var upper:=rig.get_bone_global_pose(chest)
		upper.basis=Basis(Vector3.RIGHT,_gait_bank.x)*Basis(Vector3.BACK,-_gait_bank.y)*upper.basis
		rig.set_bone_global_pose(chest,upper)
		if head>=0:
			var gaze:=rig.get_bone_global_pose(head)
			gaze.basis=Basis(Vector3.BACK,_gait_bank.y*.62)*Basis(Vector3.RIGHT,-_gait_bank.x*.46)*gaze.basis
			rig.set_bone_global_pose(head,gaze)
	if sitting:_fit_driver_spine(rig,bones)
	# Free limbs follow the physical stroke first. Explicit held-object and
	# release poses below retain final authority over the occupied right arm.
	swim_pose.apply_arms(self,rig,bones)
	# Rebase the prop to the just-evaluated ear before solving the hand.
	if phone_ear_pose_update.is_valid():phone_ear_pose_update.call()
	_support_steering_reach(rig,bones,delta,sitting)
	if _drive_weight > 0.01 and _drive_targets.size() == 2:
		_reach_hand(rig,bones,"R",_drive_targets[0],_drive_weight)
		_reach_hand(rig,bones,"L",_drive_targets[1],_drive_weight)
		if _grip_bases.size()==2:
			_pose_hand_basis(rig,bones,"R",_grip_bases[0],_drive_weight)
			_pose_hand_basis(rig,bones,"L",_grip_bases[1],_drive_weight)
		_grip_fingers(rig,bones,"R",_grip_strength,_drive_weight)
		_grip_fingers(rig,bones,"L",_grip_strength,_drive_weight)
		if _drive_is_steering and _grip_bases.size()==2:
			_steering_finger_contacts(rig,bones,"R",_drive_weight)
			_steering_finger_contacts(rig,bones,"L",_drive_weight)
	elif _phone_weight > 0.01:
		var elbow_hint:=Vector3(-.48,-1.,.08).lerp(Vector3(-.35,-1.,.38),_phone_ear_blend)
		_reach_hand(rig,bones,"R",_phone_target,_phone_weight,elbow_hint)
		# Actual weighted skin calibration: hand X follows the fingers, hand Y
		# is the palm normal. The palm faces the case; fingers cross its back.
		var wrist: int=bones.get("R Hand",-1)
		if wrist>=0:
			var pose:=rig.get_bone_global_pose(wrist)
			var axes:=rig.global_basis.inverse()*_phone_basis
			var grip:=Basis(-axes.x,axes.z,axes.y).orthonormalized()
			pose.basis=pose.basis.orthonormalized().slerp(grip,_phone_weight)
			rig.set_bone_global_pose(wrist,pose)
		_grip_fingers(rig,bones,"R",0.28,_phone_weight)
		if _phone_relaxed_grip and model_index==0:
			_phone_relaxed_contacts(rig,bones,_phone_weight)
		else:
			_phone_finger_contacts(rig,bones,_phone_weight)
		# The authored texting clip raises BOTH arms. Its unused left forearm
		# crossed the close handset camera and occluded the touch screen/selfie.
		# Rest that hand alongside the body while the user operates the screen.
		var rest_hand := global_transform*Vector3(0.30,0.86,0.015)
		_reach_hand(rig,bones,"L",rest_hand,_phone_weight,Vector3(1.0,-0.8,0.10))
		_pose_hand_basis(rig,bones,"L",global_basis*Basis(Vector3.DOWN,Vector3.LEFT,Vector3.FORWARD),_phone_weight)
		_grip_fingers(rig,bones,"L",0.05,_phone_weight)
	elif solo_punch_weight > .001:
		# Original stylised upper-body overlay. Spine silhouette and trailing
		# free arm follow the same signed motion arc; don't disturb base legs.
		if chest>=0:
			var gesture:=rig.get_bone_global_pose(chest)
			gesture.basis=Basis(Vector3.UP,solo_gesture_shape*.20)*Basis(Vector3.RIGHT,solo_gesture_shape*.065)*gesture.basis
			rig.set_bone_global_pose(chest,gesture)
		var free_arm:int=bones.get("L UpperArm",-1)
		if free_arm>=0:
			var arm_pose:=rig.get_bone_global_pose(free_arm)
			arm_pose.basis=Basis(Vector3.RIGHT,-solo_gesture_shape*.17)*arm_pose.basis
			rig.set_bone_global_pose(free_arm,arm_pose)
		_reach_hand(rig,bones,"R",solo_punch_target,solo_punch_weight)
		_pose_hand_basis(rig,bones,"R",solo_punch_basis,solo_punch_weight)
		_grip_fingers(rig,bones,"R",1.45,solo_punch_weight)
	elif accessory_contact.is_valid():
		var mount:Transform3D=accessory_contact.call()
		if mount.is_finite():
			_reach_hand(rig,bones,"R",mount.origin,1.0,Vector3(-.62,-.86,.12))
			_pose_hand_basis(rig,bones,"R",mount.basis,1.0)
			_grip_fingers(rig,bones,"R",.72,1.0)
	elif action_name == "door" and _has_interaction_target:
		var reach:float=sin(PI*action_progress)
		# Vehicle latches can sit well below the standing shoulder. Reuse the
		# planted-leg reach solve at a restrained depth instead of stretching
		# the arms or moving the player's physics body.
		if _face_vehicle_handle and not sitting:
			var depth:=clampf(.35+(.76-(_interaction_target.y-global_position.y))*1.65,.18,.60)
			_crouch_for_reach(rig,bones,depth*reach)
		_reach_right_hand(rig, bones, _interaction_target, reach)
	elif action_name in ["pickup", "place"]:
		_stone_action_pose(rig,bones,sitting or _swim_weight>.1)
	elif action_name == "touch":
		# Water contact keeps its separately validated local-surface reach.
		var reach: float = sin(action_progress * PI)
		var spine: int = int(bones.get("Spine", -1))
		if spine >= 0 and not sitting:
			_crouch_for_reach(rig, bones, reach)
		var target: Vector3 = global_transform * Vector3(-0.26, 1.02 - reach * 0.80, 0.46)
		if _has_interaction_target and action_progress < 0.62:
			target = target.lerp(_interaction_target + Vector3.UP * 0.06, reach)
		_reach_right_hand(rig, bones, target, reach)
	elif action_name == "throw":
		var windup: float = sin(minf(action_progress / 0.48, 1.0) * PI * 0.5)
		var target_local := Vector3(-0.28, 1.10 + windup * 0.42, -0.13)
		if action_progress > 0.43:
			target_local = target_local.lerp(Vector3(-0.20, 1.43, 0.65), clampf((action_progress - 0.43) / 0.20, 0.0, 1.0))
		var throw_weight:=1.0-smoothstep(0.72,1.0,action_progress)
		_reach_right_hand(rig, bones, global_transform * target_local, throw_weight)
		_pose_hand_basis(rig,bones,"R",_stone_hand_basis(smoothstep(.40,.61,action_progress)*.85),throw_weight)
		_grip_fingers(rig,bones,"R",.68*(1.0-smoothstep(.57,.75,action_progress)),throw_weight)
	elif _carrying:
		_stone_carry_pose(rig,bones)
	elif jump_pose.balance_weight > 0.001:
		jump_pose.apply_balance(self, rig, bones)


func _phone_relaxed_contacts(rig: Skeleton3D, bones: Dictionary, weight: float) -> void:
	var rig_pose:=rig.global_transform
	var rig_inverse:=rig_pose.affine_inverse()
	var grip := Transform3D(_phone_basis,_phone_target-_phone_basis*PhoneModel.GRIP_OFFSET)
	var case_frame := grip*PhoneModel.player_grip_frame(true).affine_inverse()
	var inverse := case_frame.affine_inverse()
	# First three fingers run almost parallel down the back. The little
	# finger approaches the lower rim from below. These are distal-joint
	# goals, not fingertip positions: keep the final phalanx on the same
	# diagonal instead of bending it sharply back toward the knuckles.
	var direction := Vector3(-.46,1.,0.).normalized()
	var little_direction := Vector3(-.50,.78,0.).normalized()
	for digit in range(1,5):
		var id := rig.find_bone("Bip01 R Finger%d"%digit)
		if id<0:continue
		var axis := little_direction if digit==4 else direction
		var joint:Vector3 = inverse*(rig_pose*rig.get_bone_global_pose(id)).origin
		var goal:Vector3 = joint+axis*[0.,.059,.067,.062,.047][digit]
		goal.z=[0.,-.011,-.010,-.010,-.009][digit]
		_place_digit(rig,bones,"R",digit,case_frame*goal,-case_frame.basis.z,case_frame.basis*axis,weight,rig_inverse)
	# Thumb opposes the back pads from the side, outside the touch surface.
	_place_digit(rig,bones,"R",0,case_frame*Vector3(.046,-.063,-.007),_phone_thumb_pole(rig,bones),case_frame.basis*Vector3(-.18,1.,0.).normalized(),weight,rig_inverse)


func _phone_finger_contacts(rig: Skeleton3D, bones: Dictionary, weight: float) -> void:
	var rig_pose:=rig.global_transform
	var rig_inverse:=rig_pose.affine_inverse()
	var handset:=Transform3D(_phone_basis,_phone_target-_phone_basis*PhoneModel.GRIP_OFFSET)
	var inverse:=handset.affine_inverse()
	for digit in range(1,5):
		var base:int=rig.find_bone("Bip01 R Finger%d"%digit)
		if base<0:continue
		var at:Vector3=inverse*(rig_pose*rig.get_bone_global_pose(base)).origin
		# Distal finger pads rest on the real back/left edge; their joints never
		# get stretched. The pole arches the knuckle away from the glass.
		var target:=handset*Vector3(-.027,clampf(at.y,-.066,.056),-.011)
		_place_digit(rig,bones,"R",digit,target,-_phone_basis.z,-_phone_basis.x,weight,rig_inverse)
	# Opposing thumb pad contacts the side frame outside the touch rectangle.
	# The player's short thumb chain folded sharply above its palm at y=.010.
	# A lower point on the same real side frame preserves contact and relaxes
	# that joint without changing the wrist, mesh or other four finger targets.
	var thumb_y:float=-.018 if model_index==0 else .010
	_place_digit(rig,bones,"R",0,handset*Vector3(.044,thumb_y,-.012),_phone_thumb_pole(rig,bones),-_phone_basis.y,weight,rig_inverse)

func _phone_thumb_pole(rig: Skeleton3D, bones: Dictionary) -> Vector3:
	var fallback:Vector3=_phone_basis.x-_phone_basis.z*.45
	if model_index!=0:return fallback
	# The original fixed outward pole turned the player's thumb root 115 degrees
	# from rest and collapsed the skin shared with the palm. Choose the nearest
	# bend plane of the already evaluated thumb instead. The analytic solve keeps
	# the same tip contact, bone lengths and distal direction; no mesh is replaced.
	if not bones.has("phone_thumb_pole"):
		bones["phone_thumb_pole"]=Vector2i(rig.find_bone("Bip01 R Finger0"),rig.find_bone("Bip01 R Finger01"))
	var ids:Vector2i=bones["phone_thumb_pole"]
	if ids.x<0 or ids.y<0:return fallback
	var first:Vector3=rig.get_bone_global_pose(ids.y).origin-rig.get_bone_global_pose(ids.x).origin
	if first.length_squared()<.000001:return fallback
	return (rig.global_basis*first).normalized()

func _place_digit(rig: Skeleton3D, bones: Dictionary, side: String, digit: int,
		target_world: Vector3, pole_world: Vector3, tip_direction: Vector3, weight: float, rig_inverse:Transform3D) -> void:
	if weight<=.001:return
	var key:="digit_%s_%d"%[side,digit]
	if not bones.has(key):
		var found:Array[int]=[]
		for joint in 3:found.append(rig.find_bone("Bip01 %s Finger%d%s"%[side,digit,"" if joint==0 else str(joint)]))
		bones[key]=found
	var ids:Array=bones[key]
	if ids[0]<0 or ids[1]<0 or ids[2]<0:return
	var base:=rig.get_bone_global_pose(ids[0]);var middle:=rig.get_bone_global_pose(ids[1]);var tip:=rig.get_bone_global_pose(ids[2])
	var target:=rig_inverse*target_world;var offset:=target-base.origin
	var first:=base.origin.distance_to(middle.origin);var second:=middle.origin.distance_to(tip.origin)
	if first<.001 or second<.001 or offset.length_squared()<.000001:return
	var distance:=clampf(offset.length(),absf(first-second)+.0005,first+second-.0005)
	var direction:=offset.normalized();var pole:=rig_inverse.basis*pole_world
	var perpendicular:=pole-direction*pole.dot(direction)
	if perpendicular.length_squared()<.000001:perpendicular=direction.cross(Vector3.RIGHT if absf(direction.x)<.9 else Vector3.UP)
	perpendicular=perpendicular.normalized()
	var along:=(first*first-second*second+distance*distance)/(2.0*distance)
	var bend:=base.origin+direction*along+perpendicular*sqrt(maxf(first*first-along*along,0))
	var turn:=Quaternion((middle.origin-base.origin).normalized(),(bend-base.origin).normalized())
	base.basis=Basis(Quaternion.IDENTITY.slerp(turn,weight))*base.basis;rig.set_bone_global_pose(ids[0],base)
	middle=rig.get_bone_global_pose(ids[1]);tip=rig.get_bone_global_pose(ids[2])
	turn=Quaternion((tip.origin-middle.origin).normalized(),(target-middle.origin).normalized())
	middle.basis=Basis(Quaternion.IDENTITY.slerp(turn,weight))*middle.basis;rig.set_bone_global_pose(ids[1],middle)
	tip=rig.get_bone_global_pose(ids[2])
	var desired:Vector3=(rig_inverse.basis*tip_direction).normalized()
	turn=Quaternion(tip.basis.x.normalized(),desired)
	tip.basis=Basis(Quaternion.IDENTITY.slerp(turn,weight))*tip.basis;rig.set_bone_global_pose(ids[2],tip)


func _stone_hand_basis(tilt:=0.0) -> Basis:
	# Weighted skin and bind-pose measurements on BOTH hands establish X as
	# finger direction and +Y as the palm normal (the fingers curl toward +Y).
	# The small pickup tilt keeps the heel of the real palm clear of the ground.
	return (global_basis*Basis(Vector3.RIGHT,tilt)*Basis(Vector3.BACK,Vector3.UP,Vector3.LEFT)).orthonormalized()

func _stone_grip_offset(hand_basis: Basis) -> Vector3:
	return hand_basis.x*.065+hand_basis.y*.055

func _stone_carry_pose(rig: Skeleton3D, bones: Dictionary) -> void:
	var basis:=_stone_hand_basis()
	_reach_hand(rig,bones,"R",global_transform*Vector3(-.28,1.18,.42),1.0,Vector3(-.65,-.65,.10))
	_pose_hand_basis(rig,bones,"R",basis,1.0)
	_grip_fingers(rig,bones,"R",.68,1.0)

func _stone_action_pose(rig: Skeleton3D, bones: Dictionary, sitting: bool) -> void:
	var p:=action_progress
	var crouch:=smoothstep(0.0,.48,p)*(1.0-smoothstep(.62,1.0,p))
	if not sitting:
		_crouch_for_reach(rig,bones,crouch)
		# The old generic water reach left the shoulder too high for a palm
		# underneath a ground stone. Bend the stone action's torso farther while
		# preserving the same planted feet; do not stretch the forearm bones.
		var spine:int=bones.get("Spine",-1)
		if spine>=0:
			var torso:=rig.get_bone_global_pose(spine)
			var reach_extra:=clampf((global_position.distance_to(_interaction_target)-.50)*.75,0.0,.20) if _has_interaction_target else 0.0
			torso.basis=Basis(Vector3.RIGHT,crouch*(.38+reach_extra))*torso.basis
			rig.set_bone_global_pose(spine,torso)
		_reach_hand(rig,bones,"L",global_transform*Vector3(.27,.42,.29),crouch,Vector3(.65,-.40,.10))
		_grip_fingers(rig,bones,"L",.08,crouch)
	var carry:=global_transform*Vector3(-.28,1.18,.42)
	var lift:=smoothstep(.58,1.0,p)
	var tilt:=.50*(1.0-lift) if action_name=="pickup" else .50
	var basis:=_stone_hand_basis(tilt)
	var center:Vector3=_interaction_target if _has_interaction_target else global_transform*Vector3(-.28,.10,.48)
	var contact:=center-_stone_grip_offset(basis)
	var target:=contact.lerp(carry,lift) if action_name=="pickup" else carry.lerp(contact,smoothstep(0.0,.52,p))
	var weight:=smoothstep(0.0,.42,p) if action_name=="pickup" else 1.0-smoothstep(.58,1.0,p)
	var fingers:=.68*smoothstep(.24,.58,p) if action_name=="pickup" else .68*(1.0-smoothstep(.58,.78,p))
	if action_name=="pickup" and p>.58 and not _carrying:
		weight*=1.0-lift;fingers=0.0
	_reach_hand(rig,bones,"R",target,weight,Vector3(-.65,-.60,.12))
	_pose_hand_basis(rig,bones,"R",basis,weight)
	_grip_fingers(rig,bones,"R",fingers,weight)


func _crouch_for_reach(rig: Skeleton3D, bones: Dictionary, weight: float) -> void:
	# Lower the hips and solve each leg back to its sampled foot contact. A hand
	# cannot reach a ground-level pebble by bending the spine alone.
	var pelvis: int = int(bones.get("Pelvis", -1))
	if pelvis < 0:
		return
	var feet: Dictionary = {}
	for side in ["L", "R"]:
		var foot: int = int(bones.get(side + " Foot", -1))
		if foot >= 0:
			feet[side] = rig.get_bone_global_pose(foot)
	var hips: Transform3D = rig.get_bone_global_pose(pelvis)
	hips.origin += Vector3(0.0, -0.60, -0.02) * weight
	rig.set_bone_global_pose(pelvis, hips)
	var spine: int = int(bones.get("Spine", -1))
	if spine >= 0:
		var torso: Transform3D = rig.get_bone_global_pose(spine)
		torso.basis = Basis(Vector3.RIGHT, weight * 1.15) * torso.basis
		rig.set_bone_global_pose(spine, torso)
	for side in feet:
		var upper: int = int(bones.get(side + " Thigh", -1))
		var lower: int = int(bones.get(side + " Calf", -1))
		var foot: int = int(bones.get(side + " Foot", -1))
		if upper < 0 or lower < 0 or foot < 0:
			continue
		var upper_pose: Transform3D = rig.get_bone_global_pose(upper)
		var lower_pose: Transform3D = rig.get_bone_global_pose(lower)
		var foot_pose: Transform3D = rig.get_bone_global_pose(foot)
		var planted: Transform3D = feet[side]
		var offset: Vector3 = planted.origin - upper_pose.origin
		var first_length: float = upper_pose.origin.distance_to(lower_pose.origin)
		var second_length: float = lower_pose.origin.distance_to(foot_pose.origin)
		var distance: float = clampf(offset.length(), absf(first_length - second_length) + 0.001, first_length + second_length - 0.001)
		var direction: Vector3 = offset.normalized()
		var pole := Vector3(0.0, 0.0, 1.0)
		var perpendicular: Vector3 = (pole - direction * pole.dot(direction)).normalized()
		var along: float = (first_length * first_length - second_length * second_length + distance * distance) / (2.0 * distance)
		var height: float = sqrt(maxf(first_length * first_length - along * along, 0.0))
		var knee: Vector3 = upper_pose.origin + direction * along + perpendicular * height
		var before: Vector3 = (lower_pose.origin - upper_pose.origin).normalized()
		var after: Vector3 = (knee - upper_pose.origin).normalized()
		upper_pose.basis = Basis(Quaternion(before, after)) * upper_pose.basis
		rig.set_bone_global_pose(upper, upper_pose)
		lower_pose = rig.get_bone_global_pose(lower)
		foot_pose = rig.get_bone_global_pose(foot)
		before = (foot_pose.origin - lower_pose.origin).normalized()
		after = (planted.origin - lower_pose.origin).normalized()
		lower_pose.basis = Basis(Quaternion(before, after)) * lower_pose.basis
		rig.set_bone_global_pose(lower, lower_pose)
		foot_pose = rig.get_bone_global_pose(foot)
		foot_pose.basis = planted.basis
		rig.set_bone_global_pose(foot, foot_pose)


## Original bounded hand-contact poses. Absolute rest-relative finger targets
## are blended over the authored clip; reset_bone_poses prevents accumulation.
func _pose_hand_basis(rig: Skeleton3D, bones: Dictionary, side: String, world_basis: Basis, weight: float) -> void:
	var hand: int = bones.get(side+" Hand",-1)
	if hand<0 or weight<=0.001: return
	var pose := rig.get_bone_global_pose(hand)
	var goal := (rig.global_basis.inverse()*world_basis).orthonormalized()
	pose.basis = pose.basis.orthonormalized().slerp(goal,clampf(weight,0.0,1.0))
	rig.set_bone_global_pose(hand,pose)

func _grip_fingers(rig: Skeleton3D, bones: Dictionary, side: String, strength: float, weight: float) -> void:
	if weight<=0.001: return
	var key := "grip_"+side
	if not bones.has(key):
		var fingers: Array[Dictionary] = []
		for finger in 5:
			for joint in 3:
				var title := "Bip01 %s Finger%d%s"%[side,finger,"" if joint==0 else str(joint)]
				var index := rig.find_bone(title)
				if index>=0:
					var base_angle:float=([0.36,0.55,0.42] if finger==0 else [0.60,1.10,0.72])[joint]
					fingers.append({"index":index,"thumb":finger==0,"joint":joint,"base_angle":base_angle,"rest_q":rig.get_bone_rest(index).basis.get_rotation_quaternion()})
		bones[key]=fingers
	var strength_key:=key+"_strength"
	if not bones.has(strength_key) or float(bones[strength_key])!=strength:
		bones[strength_key]=strength
		for finger:Dictionary in bones[key]:
			var angle:float=float(finger.base_angle)*strength
			var rest:Quaternion=finger.rest_q
			finger.goal=rest*Quaternion(Vector3.BACK,angle)
	var blend:=clampf(weight,0.0,1.0)
	for finger:Dictionary in bones[key]:
		var goal:Quaternion=finger.goal
		var before:=rig.get_bone_pose_rotation(int(finger.index))
		rig.set_bone_pose_rotation(int(finger.index),before.slerp(goal,blend))

func _steering_finger_contacts(rig:Skeleton3D,bones:Dictionary,side:String,weight:float) -> void:
	var rig_pose:=rig.global_transform
	var rig_inverse:=rig_pose.affine_inverse()
	# Only a wheel pose with explicit bases uses this solve. Fishing, sacks,
	# phones, stones and the generic two-hand API retain their existing poses.
	var key:="steering_digit_bases_"+side
	if not bones.has(key):
		var bases:Array[int]=[]
		for digit:int in 5:bases.append(rig.find_bone("Bip01 %s Finger%d"%[side,digit]))
		bones[key]=bases
	var inverse:=_drive_wheel_frame.affine_inverse()
	for digit:int in 5:
		var base:int=bones[key][digit]
		if base<0:continue
		var at:Vector3=inverse*(rig_pose*rig.get_bone_global_pose(base)).origin
		var radial:=Vector3(at.x,at.y,0)
		if radial.length_squared()<.000001:continue
		radial=radial.normalized()
		# Four distal pads wrap the far side of the unchanged 0.19 m rim;
		# the thumb opposes them on its near/inner surface. The existing
		# analytic digit solver retains both imported phalanx lengths.
		var local_target:=radial*(_drive_rim.x-.015 if digit==0 else _drive_rim.x)+Vector3(0,0,_drive_rim.y+.003 if digit==0 else -_drive_rim.y-.008)
		if _drive_wrap_outer:
			local_target=radial*(_drive_rim.x+.014 if digit==0 else _drive_rim.x)+Vector3(0,0,_drive_rim.y+.005 if digit==0 else -_drive_rim.y-.008)
		var pole:Vector3=_drive_wheel_frame.basis.z*(1.0 if digit==0 else -1.0)
		_place_digit(rig,bones,side,digit,_drive_wheel_frame*local_target,pole,(_drive_wheel_frame.basis*radial)*(1. if _drive_wrap_outer else -1.),weight,rig_inverse)

func _steering_reach_fits(angle:float,pivot:Vector3,shoulders:Array[Vector3],targets:Array[Vector3],reach_squared:Array[float]) -> bool:
	var turn:=Basis(Vector3.RIGHT,angle)
	for side:int in 2:
		var shoulder:Vector3=pivot+turn*(shoulders[side]-pivot)
		if shoulder.distance_squared_to(targets[side])>reach_squared[side]:return false
	return true


func _support_steering_reach(rig:Skeleton3D,bones:Dictionary,delta:float,sitting:bool) -> void:
	# Fixed rim grips can cross the driver's midline at a large wheel angle.
	# Bring the real shoulder chain into reach by rotating the seated spine;
	# the pelvis, legs, seat, camera, rim targets and imported lengths stay put.
	# Fishing and two-handed carrying explicitly opt out of this seat support.
	if not _drive_is_steering:
		_drive_spine_lean=0.0
		return
	var spine:int=bones.get("Spine",-1)
	if spine<0:return
	var torso:Transform3D=rig.get_bone_global_pose(spine)
	var wanted:=0.0
	if sitting and _drive_weight>.01 and _drive_targets.size()==2:
		var shoulders:Array[Vector3]=[]
		var targets:Array[Vector3]=[]
		var reach_squared:Array[float]=[]
		for side:String in ["R","L"]:
			var upper:int=bones.get(side+" UpperArm",-1)
			var lower:int=bones.get(side+" Forearm",-1)
			var hand:int=bones.get(side+" Hand",-1)
			if upper<0 or lower<0 or hand<0:return
			var shoulder:Vector3=rig.get_bone_global_pose(upper).origin
			var elbow:Vector3=rig.get_bone_global_pose(lower).origin
			var wrist:Vector3=rig.get_bone_global_pose(hand).origin
			shoulders.append(shoulder)
			targets.append(rig.to_local(_drive_targets[targets.size()]))
			var reach:float=maxf(.01,shoulder.distance_to(elbow)+elbow.distance_to(wrist)-.022)
			reach_squared.append(reach*reach)
		if not _steering_reach_fits(0.0,torso.origin,shoulders,targets,reach_squared):
			# Bounded search for the smallest supported posture, not a target
			# clamp or limb stretch. An unreachable target remains observable.
			var low:=0.0
			wanted=.56
			for step:int in 14:
				var trial:float=float(step+1)*.04
				if _steering_reach_fits(trial,torso.origin,shoulders,targets,reach_squared):
					wanted=trial
					break
				low=trial
			for refinement:int in 3:
				var middle:float=(low+wanted)*.5
				if _steering_reach_fits(middle,torso.origin,shoulders,targets,reach_squared):wanted=middle
				else:low=middle
	_drive_spine_lean=move_toward(_drive_spine_lean,wanted,delta*2.4)
	if _drive_spine_lean>.0001 and _drive_weight>.01:
		# In this imported Rocketbox hierarchy both thighs are children of
		# Spine, not Pelvis. Counterpose those actual hip joints after the torso
		# rotation so seated legs/feet retain their evaluated global transforms.
		var left:int=bones.get("L Thigh",-1)
		var right:int=bones.get("R Thigh",-1)
		var left_pose:Transform3D=rig.get_bone_global_pose(left) if left>=0 else Transform3D.IDENTITY
		var right_pose:Transform3D=rig.get_bone_global_pose(right) if right>=0 else Transform3D.IDENTITY
		torso.basis=Basis(Vector3.RIGHT,_drive_spine_lean*_drive_weight)*torso.basis
		rig.set_bone_global_pose(spine,torso)
		if left>=0:rig.set_bone_global_pose(left,left_pose)
		if right>=0:rig.set_bone_global_pose(right,right_pose)


func _reach_right_hand(rig: Skeleton3D, bones: Dictionary, world_target: Vector3, weight: float) -> void:
	_reach_hand(rig,bones,"R",world_target,weight)

func _reach_hand(rig: Skeleton3D, bones: Dictionary, side: String, world_target: Vector3, weight: float, pole_hint:=Vector3.ZERO) -> void:
	var upper: int = int(bones.get(side+" UpperArm", -1))
	var lower: int = int(bones.get(side+" Forearm", -1))
	var hand: int = int(bones.get(side+" Hand", -1))
	if upper < 0 or lower < 0 or hand < 0 or weight <= 0.001:
		return
	var shoulder_pose: Transform3D = rig.get_bone_global_pose(upper)
	var elbow_pose: Transform3D = rig.get_bone_global_pose(lower)
	var hand_pose: Transform3D = rig.get_bone_global_pose(hand)
	var target: Vector3 = hand_pose.origin.lerp(rig.to_local(world_target), clampf(weight, 0.0, 1.0))
	var offset: Vector3 = target - shoulder_pose.origin
	var upper_length: float = shoulder_pose.origin.distance_to(elbow_pose.origin)
	var lower_length: float = elbow_pose.origin.distance_to(hand_pose.origin)
	var distance: float = clampf(offset.length(), absf(upper_length - lower_length) + 0.01, upper_length + lower_length - 0.01)
	if offset.length_squared() < 0.0001:
		return
	var direction: Vector3 = offset.normalized()
	var pole := Vector3(-1.0 if side=="R" else 1.0, -0.30, 0.12)
	if not pole_hint.is_zero_approx(): pole=pole_hint
	var perpendicular: Vector3 = (pole - direction * pole.dot(direction)).normalized()
	var along: float = (upper_length * upper_length - lower_length * lower_length + distance * distance) / (2.0 * distance)
	var height: float = sqrt(maxf(upper_length * upper_length - along * along, 0.0))
	var desired_elbow: Vector3 = shoulder_pose.origin + direction * along + perpendicular * height
	var old_direction: Vector3 = (elbow_pose.origin - shoulder_pose.origin).normalized()
	var new_direction: Vector3 = (desired_elbow - shoulder_pose.origin).normalized()
	shoulder_pose.basis = Basis(Quaternion(old_direction, new_direction)) * shoulder_pose.basis
	rig.set_bone_global_pose(upper, shoulder_pose)
	# The forearm position follows the new upper arm before the second solve.
	elbow_pose = rig.get_bone_global_pose(lower)
	hand_pose = rig.get_bone_global_pose(hand)
	old_direction = (hand_pose.origin - elbow_pose.origin).normalized()
	new_direction = (target - elbow_pose.origin).normalized()
	if new_direction.length_squared() > 0.001:
		elbow_pose.basis = Basis(Quaternion(old_direction, new_direction)) * elbow_pose.basis
		rig.set_bone_global_pose(lower, elbow_pose)


func hand_transform() -> Transform3D:
	var rig: Skeleton3D = arms_skeleton if _first_person and arms_skeleton != null else skeleton
	var cache: Dictionary = _arm_bones if rig == arms_skeleton else _bones
	var hand: int = int(cache.get("R Hand", -1))
	if rig != null and hand >= 0:
		var pose: Transform3D = rig.global_transform * rig.get_bone_global_pose(hand)
		if _carrying or action_name in ["pickup","place","throw"]:
			var palm:=pose.basis.orthonormalized()
			pose.origin+=_stone_grip_offset(palm)
			pose.basis=Basis(palm.z,palm.y,-palm.x).orthonormalized()
		else:
			pose.origin += pose.basis.x.normalized() * 0.045
		return pose
	return global_transform.translated_local(Vector3(-0.28, 1.1, 0.42))


func get_hand_transform() -> Transform3D:
	return hand_transform()


func get_foot_contact(side: float) -> Dictionary:
	# Shoe sole calibration comes from the actual weighted player skin/bind poses:
	# Foot-local x points down; y points along the sole. It is not the body origin.
	if not ready_for_animation or skeleton==null or not is_inside_tree():return {}
	var foot_id:int=_bones.get(("L" if side<0 else "R")+" Foot",-1)
	if foot_id<0:return {}
	var pose:Transform3D=skeleton.global_transform*skeleton.get_bone_global_pose(foot_id)
	var sole:=pose*SOLE_MARKER
	var forward:=pose.basis.y.normalized()
	var up:=-pose.basis.x.normalized()
	var query:=PhysicsRayQueryParameters3D.create(sole+Vector3.UP*.16,sole-Vector3.UP*.18,1|16)
	var owner_body:=get_parent() as PhysicsBody3D
	if owner_body!=null:query.exclude=[owner_body.get_rid()]
	var hit:=get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():return {"supported":false,"sole":sole,"clearance":INF,"side":side}
	var normal:Vector3=hit.normal
	var clearance:float=(sole-(hit.position as Vector3)).dot(normal)
	forward=forward.slide(normal).normalized()
	return {"supported":absf(clearance)<=.036 and up.dot(normal)>.72 and normal.y>.72,
		"sole":sole,"position":hit.position,"normal":normal,"forward":forward,
		"clearance":clearance,"sole_up":up,"side":side,"collider":hit.collider}


func diagnostics() -> Dictionary:
	return {"authored_skin": ready_for_animation, "model": model_index,
		"bones": skeleton.get_bone_count() if skeleton != null else 0,
		"clip": active_clip, "action": action_name, "first_person_arms": _first_person and arms != null}

func _ground_feet(delta: float, preserve_swing:=false) -> void:
	# Close actors only; two support rays, never a second body simulation.
	var view := get_viewport().get_camera_3d()
	if view != null and view.global_position.distance_squared_to(global_position)>196.0: return
	var owner_body := get_parent() as PhysicsBody3D
	for side in ["L","R"]:
		var upper: int = _bones.get(side+" Thigh",-1)
		var lower: int = _bones.get(side+" Calf",-1)
		var foot_id: int = _bones.get(side+" Foot",-1)
		if upper<0 or lower<0 or foot_id<0: continue
		var foot := skeleton.get_bone_global_pose(foot_id)
		var world := skeleton.global_transform*foot.origin
		var foot_pose:=skeleton.global_transform*foot
		var sole_probe:=ShoeHull.lowest(_sole_sets[side],foot_pose,Vector3.UP) if not _sole_sets[side].is_empty() else foot_pose*SOLE_MARKER
		var query := PhysicsRayQueryParameters3D.create(sole_probe+Vector3.UP*.33,sole_probe-Vector3.UP*.36,1|16)
		if owner_body!=null: query.exclude=[owner_body.get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		var physical_contact:=Vector3.INF
		if not hit.is_empty():
			physical_contact=hit.position
			var surface:Vector3=hit.position
			surface.y=_shoe_support.skin_y(self,surface);hit.position=surface
		var wanted := 0.0
		if preserve_swing and not hit.is_empty():
			# A flat floor must not drag the swinging shoe down during toe-off.
			# Follow terrain offset relative to the actor's support plane, not a
			# constant ankle height. Airborne shoes smoothly release the offset.
			var sole:=skeleton.global_transform*(foot*SOLE_MARKER)
			var ground:float=(hit.position as Vector3).y
			var lift:=sole.y-global_position.y-_shoe_support.lift
			var terrain_delta:=ground-global_position.y-_shoe_support.lift
			var weight:=1.-smoothstep(.04,.14,lift)
			wanted=clampf(maxf(terrain_delta*weight,ground-sole.y-.003),-.16,.19)
		elif not hit.is_empty() and world.y-global_position.y < 0.23:
			wanted = clampf((hit.position as Vector3).y+0.065-world.y,-0.16,0.19)
		_feet_offset[side] = move_toward(float(_feet_offset[side]),wanted,delta*1.6)
		var turn_offset:=_turn_sole_correction(side,foot,hit,delta) if _pivot_active or _turn_corrections.has(side) else Vector3.ZERO
		if not _market_plants.is_empty():turn_offset+=_market_sole_step(side,foot,hit)
		if not _brake_from.is_empty():turn_offset+=_brake_sole_step(side,foot,hit,float(_feet_offset[side]))
		if not hit.is_empty() and _brake_from.is_empty() and not _pivot_active and _market_plants.is_empty():
			# The heel, not the ball marker, is lowest on first contact. Never
			# pull an airborne toe down; only remove a measured intersection.
			var inset:=float((hit.position as Vector3).y)-sole_probe.y
			inset=maxf(inset,ShoeHull.edge_inset(self,_shoe_support,_sole_sets[side],foot_pose,sole_probe,physical_contact,hit.normal))
			_feet_offset[side]=maxf(float(_feet_offset[side]),clampf(inset,-.16,.19))
		if absf(_feet_offset[side])<.003 and turn_offset.length_squared()<.000009:continue
		var destination:=skeleton.to_local(world+Vector3.UP*float(_feet_offset[side])+turn_offset)
		var hip := skeleton.get_bone_global_pose(upper)
		var knee := skeleton.get_bone_global_pose(lower)
		var first := hip.origin.distance_to(knee.origin)
		var second := knee.origin.distance_to(foot.origin)
		var vector := destination-hip.origin
		var distance := clampf(vector.length(),absf(first-second)+0.002,first+second-0.002)
		var direction := vector.normalized()
		var pole := Vector3.BACK
		var perpendicular := (pole-direction*pole.dot(direction)).normalized()
		var along := (first*first-second*second+distance*distance)/(2.0*distance)
		var desired := hip.origin+direction*along+perpendicular*sqrt(maxf(first*first-along*along,0.0))
		hip.basis = Basis(Quaternion((knee.origin-hip.origin).normalized(),(desired-hip.origin).normalized()))*hip.basis
		skeleton.set_bone_global_pose(upper,hip)
		knee=skeleton.get_bone_global_pose(lower)
		var adjusted := skeleton.get_bone_global_pose(foot_id)
		knee.basis=Basis(Quaternion((adjusted.origin-knee.origin).normalized(),(destination-knee.origin).normalized()))*knee.basis
		skeleton.set_bone_global_pose(lower,knee)
		adjusted=skeleton.get_bone_global_pose(foot_id)
		adjusted.basis=foot.basis
		skeleton.set_bone_global_pose(foot_id,adjusted)
