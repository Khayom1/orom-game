extends CharacterBody3D
## One physical near goat; the manager retains identity/needs while unloaded.
const Layout=preload("res://game/rural_layout.gd")
const COAT=preload("res://shaders/goat_coat.gdshader")
const DETAILS=preload("res://shaders/goat_details.gdshader")
const Gait=preload("res://game/fauna_quality_gait.gd")
static var palette:Array[ShaderMaterial]=[]
static var details_material:ShaderMaterial
var manager:Node3D
var record:Dictionary={}
var visuals_enabled:=true
var replica:=false
var skeleton:Skeleton3D
var meshes:Array[MeshInstance3D]=[]
var _bones:Dictionary={}
var _rest:Dictionary={}
var _frames:Dictionary={}
var _animation_timer:=0.0
var _head_lower:=0.0
var _distance:=0.0
var _model:Node3D
var _gait:RefCounted
var _motion_speed:=0.0
var _gaze:=0.0
var _last_visual_distance:=0.0
var _drink_correction:=0.0
var _herd_guarded:=false
var _bound_manager_id:=0

func _ready() -> void:
	name="Goat_"+str(record.get("id","unknown"))
	# Keep the existing isolated motion/contact adapter contract. Production
	# RuralFauna supplies this complete extension; a clear-route adapter still
	# owns its disclosed route and the same ordinary physical capsule.
	_bind_manager_contract()
	add_to_group("orom_rural_goat")
	set_meta("orom_kind","animal");set_meta("display_name","Бузи чарогоҳ")
	collision_layer=0 if replica else 4;collision_mask=0 if replica else 1|4|16
	floor_snap_length=.40;floor_max_angle=deg_to_rad(48);safe_margin=.008
	var capsule:=CapsuleShape3D.new();capsule.radius=.23;capsule.height=.92
	var shape:=CollisionShape3D.new();shape.shape=capsule;shape.position.y=.47;add_child(shape)
	if not visuals_enabled:return
	var scene:PackedScene=load("res://assets/rural_fauna/goat.glb")
	_model=scene.instantiate();add_child(_model)
	_collect(_model)
	if palette.is_empty():
		for colors in [[Color("cbbda1"),Color("5a3e28")],[Color("d6c9b5"),Color("39392f")],[Color("886044"),Color("422e23")],[Color("e5d7bd"),Color("a38159")]]:
			var material:=ShaderMaterial.new();material.shader=COAT
			material.set_shader_parameter("coat_color",colors[0]);material.set_shader_parameter("marking_color",colors[1]);palette.append(material)
	if details_material==null:
		details_material=ShaderMaterial.new();details_material.shader=DETAILS
	for mesh in meshes:
		for surface in mesh.mesh.get_surface_count():
			var material:=mesh.mesh.surface_get_material(surface)
			if material!=null and material.resource_name.contains("coat"):mesh.set_surface_override_material(surface,palette[int(record.index)%4])
			elif material!=null:mesh.set_surface_override_material(surface,details_material)
	if skeleton!=null:
		for i in skeleton.get_bone_count():
			var key:=skeleton.get_bone_name(i);_bones[key]=i
			_rest[key]=skeleton.get_bone_pose_rotation(i)
			_frames[key]=(global_basis.inverse()*skeleton.global_basis*skeleton.get_bone_global_rest(i).basis).orthonormalized()
		_gait=Gait.new();_gait.setup(self,skeleton,_model,_bones)

func _collect(node:Node) -> void:
	if node is Skeleton3D:skeleton=node
	if node is MeshInstance3D:meshes.append(node)
	for child in node.get_children():_collect(child)

func _bind_manager_contract() -> void:
	_bound_manager_id=manager.get_instance_id() if is_instance_valid(manager) else 0
	_herd_guarded=_bound_manager_id!=0 and manager.has_method("constrain_motion") and manager.has_method("turn_allowed") and manager.has_method("activity_unobstructed")

func _physics_process(delta:float) -> void:
	if not is_instance_valid(manager):
		_bound_manager_id=0;_herd_guarded=false;return
	if record.is_empty() or not is_finite(delta) or delta<=0.0:return
	if _bound_manager_id!=manager.get_instance_id():_bind_manager_contract()
	if replica:
		var before:=global_position
		global_position=global_position.lerp(record.position,1.0-exp(-delta*10.0))
		rotation.y=lerp_angle(rotation.y,float(record.yaw),1.0-exp(-delta*9.0))
		velocity=record.velocity
		var moved:=Vector2(global_position.x-before.x,global_position.z-before.z).length()
		_distance+=moved;_motion_speed=moved/maxf(delta,.001)
		return
	var offset:Vector3=record.goal-global_position;offset.y=0.0
	var arrived:=offset.length()<.22
	var desired:=Vector3.ZERO
	if not arrived:
		var speed:=2.2 if record.state=="flee" else .85
		desired=offset.normalized()*minf(speed,offset.length()/maxf(delta,.001))
	# Arrived animals still have a physical body. They must participate in
	# temporary hazard/spacing decisions without losing their durable activity.
	desired=manager.steer(self,desired)
	if manager.stream!=null and not manager.stream.is_area_ready(global_position+desired*.5,1.2):desired=Vector3.ZERO
	velocity.x=move_toward(velocity.x,desired.x,delta*4.0)
	velocity.z=move_toward(velocity.z,desired.z,delta*4.0)
	if _herd_guarded:
		var constrained:Vector3=manager.constrain_motion(self,Vector3(velocity.x,0,velocity.z),delta)
		velocity.x=constrained.x;velocity.z=constrained.z
	velocity.y=-.6 if is_on_floor() else maxf(velocity.y-18.0*delta,-14.0)
	var previous:=global_position
	move_and_slide()
	var moved:=Vector2(global_position.x-previous.x,global_position.z-previous.z).length()
	_distance+=moved;_motion_speed=moved/maxf(delta,.001)
	if Vector2(velocity.x,velocity.z).length()>.06:
		var wanted:=lerp_angle(rotation.y,atan2(-velocity.x,-velocity.z),minf(delta*5.0,1.0))
		if not _herd_guarded or manager.turn_allowed(self,wanted):rotation.y=wanted
	elif arrived and record.state=="drink":
		var wanted:=lerp_angle(rotation.y,-PI*.5,minf(delta*4.0,1.0))
		if not _herd_guarded or manager.turn_allowed(self,wanted):rotation.y=wanted
	record.position=global_position;record.velocity=velocity;record.yaw=rotation.y
	var remaining:=Vector2(record.goal.x-global_position.x,record.goal.z-global_position.z)
	record.arrived=remaining.length()<.22 and Vector2(velocity.x,velocity.z).length()<.18 and (not _herd_guarded or manager.activity_unobstructed(record))

func _process(delta:float) -> void:
	if skeleton==null or record.is_empty():return
	var distance:float=manager.observer_distance(global_position) if manager!=null else 0.0
	_last_visual_distance=distance
	var was_visible:=visible
	visible=distance<70.0
	if visible and not was_visible and _gait!=null:_gait.invalidate_contacts()
	for mesh in meshes:mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if distance<30.0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not visible:return
	_animation_timer+=delta
	# Keep a visible fast step's swing sampled at mid-distance without
	# increasing the ordinary resting/walking or far animation budget.
	var pose_interval:=.05 if _motion_speed>1.3 and distance<36.0 else .10
	if distance>16.0 and _animation_timer<pose_interval:return
	var elapsed:=_animation_timer;_animation_timer=0.0
	animate(elapsed)

func _turn(key:String,axis:Vector3,angle:float) -> void:
	if not _bones.has(key):return
	var local_axis:Vector3=(_frames[key].inverse()*axis).normalized()
	skeleton.set_bone_pose_rotation(_bones[key],_rest[key]*Quaternion(local_axis,angle))

func animate(delta:float) -> void:
	if skeleton==null:return
	skeleton.reset_bone_poses()
	var phase:=float(record.get("phase",0.0))
	if _gait!=null:_gait.pose(delta,_motion_speed,_distance,_last_visual_distance)
	var lowered:bool=record.get("arrived",false) and record.state in ["graze","drink"]
	_head_lower=move_toward(_head_lower,1.0 if lowered else 0.0,delta*2.0)
	var neck_angle:float=-.92 if record.state=="drink" else -1.65
	var head_angle:float=-.50 if record.state=="drink" else .08
	if record.state!="drink" or not lowered:_drink_correction=lerpf(_drink_correction,0.0,1.0-exp(-delta*5.0))
	_turn("neck",Vector3.RIGHT,(neck_angle+_drink_correction)*_head_lower+sin(phase*1.7)*.018)
	_turn("head",Vector3.RIGHT,head_angle*_head_lower+sin(phase*4.1)*.018*_head_lower)
	if lowered and record.state=="drink" and _head_lower>.95 and _bones.has("neck"):
		# Body alignment changes the head's water height on a bank. Correct
		# the neck gently from the evaluated mouth, never by lowering the body
		# through its support or granting thirst reduction without contact.
		var mouth:=muzzle_position();var water:=Layout.water_height(mouth.x,mouth.z)
		if is_finite(water):
			var neck_pose:Transform3D=skeleton.global_transform*skeleton.get_bone_global_pose(int(_bones.neck))
			var axis:Vector3=neck_pose.basis*(_frames.neck.inverse()*Vector3.RIGHT)
			var derivative:float=axis.cross(mouth-neck_pose.origin).y
			if absf(derivative)>.08:
				_drink_correction=clampf(_drink_correction+clampf((water+.008-mouth.y)/derivative,-.20,.20)*(1.0-exp(-delta*5.0)),-.26,.26)
	# Restrained local gaze adds life without turning the capsule or its goal.
	var wanted_gaze:=sin(phase*.43+float(record.index))*0.055
	if _head_lower<.08 and manager!=null and is_instance_valid(manager.player):
		var toward:Vector3=manager.player.global_position-global_position
		if toward.length()<6.0 and toward.length()>2.2:
			var local:Vector3=global_basis.inverse()*toward
			wanted_gaze=clampf(atan2(-local.x,-local.z),-.28,.28)
	_gaze=lerpf(_gaze,wanted_gaze,1.0-exp(-delta*3.0))
	if _bones.has("head"):
		var axis:Vector3=(_frames.head.inverse()*Vector3.UP).normalized()
		var current:=skeleton.get_bone_pose_rotation(int(_bones.head))
		skeleton.set_bone_pose_rotation(int(_bones.head),current*Quaternion(axis,_gaze*(1.0-_head_lower)))
	_turn("tail",Vector3.UP,sin(phase*3.0+float(record.index))*.15)
	_turn("ear_L",Vector3.FORWARD,sin(phase*2.7)*.055)
	_turn("ear_R",Vector3.FORWARD,sin(phase*2.1+1.2)*.055)

func foot_positions() -> Array[Dictionary]:
	return _gait.foot_positions() if _gait!=null else []

func gait_diagnostics() -> Dictionary:
	return _gait.diagnostics() if _gait!=null else {}

func muzzle_position() -> Vector3:
	if skeleton==null or not _bones.has("head"):return global_position-global_basis.z*.85+Vector3.UP*.15
	var index:int=_bones.head
	var local:=skeleton.get_bone_global_rest(index).affine_inverse()*Vector3(0,1.065,-1.112)
	return skeleton.global_transform*skeleton.get_bone_global_pose(index)*local

func diagnostics() -> Dictionary:
	return {"id":record.get("id",""),"position":global_position,"state":record.get("state",""),"walked_m":_distance,"bones":skeleton.get_bone_count() if skeleton!=null else 0,"muzzle":muzzle_position(),"on_floor":is_on_floor(),"replica":replica,"gait":gait_diagnostics()}
