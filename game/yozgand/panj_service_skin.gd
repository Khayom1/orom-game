extends RefCounted
## Shared visible skin only. Works on an authoritative chassis or inert
## multiplayer Node3D, and never creates an AI, RPC, seat or collision object.
const Retire:=preload("transit_visual_retire.gd")
const Driver := preload("res://game/character_visual.gd")
const GROUND_MESH := preload("res://game/yozgand/panj_service_contact.tres")
const ROLL_RADIUS := .301
var body:Node3D
var visual:RefCounted
var spec:Dictionary
var role:StringName
var shell:Node3D
var driver:Node3D
var near_model:=false
var _wheels:Array[Node3D]=[]
var _wheel_bases:Array[Basis]=[]
var _lamps:Array[MeshInstance3D]=[]
var _lamp_state:=false
var _phase:=0.
var _steer:=0.

func mount(root:Node3D,source:RefCounted,key:StringName,details:Dictionary)->bool:
	body=root;visual=source;role=key;spec=details
	# A seated, publicly visible NPC is never a local first-person avatar.
	# This also applies to the non-physics guest skin/group.
	if not body.has_meta(&"district_job"):body.set_meta(&"district_job",role)
	if not set_detail(false):return false
	_decorate()
	return true

func set_detail(want_near:bool)->bool:
	if is_instance_valid(shell) and near_model==want_near:return true
	var model:String=spec.get("model","opel_astra_g")
	var shape:Node3D=visual._premium(model,"premium_near" if want_near else "premium_far")
	if shape==null:return false
	if is_instance_valid(shell):
		Retire.detach(shell);shell.queue_free()
	shell=shape
	if model=="opel_astra_g":shell.position.z=-.037
	body.add_child(shell)
	near_model=want_near;_wheels.clear();_wheel_bases.clear()
	for mesh:MeshInstance3D in shell.find_children("*","MeshInstance3D",true,false):
		mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		visual._paint(mesh,"Enamel",str(spec.tint),false)
		if str(role).begins_with("regional_"):
			mesh.visibility_range_end=173.
			mesh.visibility_range_end_margin=9.
			mesh.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	if want_near:
		for label:String in ["WheelFL","WheelFR","WheelRL","WheelRR"]:
			var part:=shell.find_child(label,true,false) as Node3D
			if is_instance_valid(part):_wheels.append(part);_wheel_bases.append(part.basis)
		_roll(0.,_steer)
		if not is_instance_valid(driver):
			driver=Driver.new();driver.name="ServiceDriver";driver.model_index=int(spec.driver_model)
			driver.position=(Vector3(-.341,.505,.082) if model=="toyota_corolla_s_2012" else Vector3(-.36,.446,.005))+Vector3(0,-.51,-.46)
			driver.rotation.y=PI
			driver.set_meta(&"actor_id",spec.driver_id);body.add_child(driver)
			if driver.ready_for_animation:driver.set_instant_vehicle_pose(true,true)
	elif is_instance_valid(driver):
		Retire.detach(driver);driver.queue_free();driver=null
	return true

static func attach_grounding(chassis:Node3D,offset_y:float)->void:
	var patch:=MeshInstance3D.new();patch.name="GroundContactShade";patch.mesh=GROUND_MESH
	patch.position.y=offset_y;patch.visibility_range_end=40.
	patch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;chassis.add_child(patch)

func _decorate()->void:
	attach_grounding(body,.016 if role==&"western_shared_taxi" or str(role).begins_with("regional_") else .047)
	# Original door strip, Cyrillic lettering, four small wheel-safe extents;
	# never load another car texture or place a real-world emergency emblem.
	if not str(spec.label).is_empty():
		var ink:=StandardMaterial3D.new();ink.albedo_color=Color(spec.stripe);ink.roughness=.65
		var stripe:=BoxMesh.new();stripe.size=Vector3(.013,.092,1.48);stripe.material=ink
		for side:float in [-1.,1.]:
			var band:=MeshInstance3D.new();band.name="ServiceStripe";band.mesh=stripe
			band.position=Vector3(side*.843,.797,.08)
			band.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;body.add_child(band)
			var text:=Label3D.new();text.text=str(spec.label);text.font_size=52
			text.pixel_size=.00144;text.outline_size=1;text.modulate=Color.WHITE
			text.position=Vector3(side*.852,.801,.06);text.rotation.y=side*PI*.5
			text.visibility_range_end=27.;text.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;body.add_child(text)
	# Brake indicators are unlit surfaces, not real lights: no new lights or shadows.
	var red:=StandardMaterial3D.new();red.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	red.albedo_color=Color("#ff6551");var lens:=BoxMesh.new()
	lens.size=Vector3(.19,.048,.014);lens.material=red
	for side:float in [-1.,1.]:
		var m:=MeshInstance3D.new();m.mesh=lens;m.position=Vector3(side*.66,.74,2.004)
		m.visible=false;m.visibility_range_end=29.;m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(m);_lamps.append(m)

func _braking(on:bool)->void:
	if _lamp_state==on:return
	_lamp_state=on
	for m in _lamps:m.visible=on

func _roll(step:float,steer:float)->void:
	_steer=steer
	_phase=fmod(_phase+step/ROLL_RADIUS,TAU)
	for i in _wheels.size():
		_wheels[i].basis=(Basis(Vector3.UP,steer) if i<2 else Basis.IDENTITY)*Basis(Vector3.RIGHT,-_phase)*_wheel_bases[i]

func retire()->void:
	# This vehicle is leaving its local or replicated service, not just moving
	# from the detailed shell to the far shell. Do not wait for _exit_tree.
	if is_instance_valid(body):Retire.detach(body)
	shell=null;driver=null;body=null;_wheels.clear();_wheel_bases.clear();_lamps.clear()
