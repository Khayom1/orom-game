extends RefCounted
## Shared visible skin only. Works on an authoritative chassis or inert
## multiplayer Node3D, and never creates an AI, RPC, seat or collision object.
const Cabin:=preload("chassis_seat_constraint.gd")
const RoadVehicles:=preload("road_vehicle_catalog.gd")
const Finish:=preload("traffic_surface_finish.gd")
const Retire:=preload("transit_visual_retire.gd")
const Seat:=preload("res://game/people/seated_near.gd")
const Driver := preload("res://game/character_visual.gd")
const GROUND_MESH := preload("res://game/yozgand/panj_service_contact.tres")
const SOLAR_HULLS:MeshLibrary=preload("res://assets/traffic_fleet/afternoon_casters.res")
const ROLL_RADIUS := .301
# Baked original local body kits; these strings do not load distant unused vans.
const WORK_SCENES := {
 &"clinic_transport":["res://assets/panj_service_bodies/clinic_far.scn","res://assets/panj_service_bodies/clinic_near.scn"],
 &"market_supply":["res://assets/panj_service_bodies/market_far.scn","res://assets/panj_service_bodies/market_near.scn"],
}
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
var _radius:=ROLL_RADIUS
var _phase:=0.
var _steer:=0.

func mount(root:Node3D,source:RefCounted,key:StringName,details:Dictionary)->bool:
	body=root;visual=source;role=key;spec=details
	_radius=float(spec.traffic_profile.radius_m) if spec.has("traffic_profile") else (.306 if WORK_SCENES.has(role) else ROLL_RADIUS)
	# A seated, publicly visible NPC is never a local first-person avatar.
	# This also applies to the non-physics guest skin/group.
	if not body.has_meta(&"district_job"):body.set_meta(&"district_job",role)
	if not set_detail(false):return false
	_decorate()
	return true

func set_detail(want_near:bool)->bool:
	if is_instance_valid(shell) and near_model==want_near:return true
	var model:String=spec.get("model","opel_astra_g")
	var dedicated:=WORK_SCENES.has(role)
	var shape:Node3D
	if spec.has("traffic_profile"):
		var profile:Dictionary=spec.traffic_profile
		# Path literals are data, not preloads. Only near cars materialize
		# detailed interiors. Godot shares meshes/materials between instances.
		var packed:=load(String(profile.near if want_near else profile.far)) as PackedScene
		if packed:shape=packed.instantiate() as Node3D
	elif dedicated:
		var sc:=load(String(WORK_SCENES[role][1 if want_near else 0])) as PackedScene
		if sc!=null:shape=sc.instantiate() as Node3D
	else:shape=visual._premium(model,"premium_near" if want_near else "premium_far")
	if shape==null:return false
	if is_instance_valid(shell):
		Retire.detach(shell);shell.queue_free()
	shell=shape
	if not dedicated and model=="opel_astra_g":shell.position.z=-.037
	body.add_child(shell)
	near_model=want_near;_wheels.clear();_wheel_bases.clear()
	for mesh:MeshInstance3D in shell.find_children("*","MeshInstance3D",true,false):
		mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if not dedicated and not spec.has("traffic_profile"):visual._paint(mesh,"Enamel",str(spec.tint),false)
		if not dedicated:Finish.apply(mesh,model,String(spec.get("road_paint_tint","")) if not spec.has("household_driver") else "")
		if str(role).begins_with("regional_"):
			mesh.visibility_range_end=173.
			mesh.visibility_range_end_margin=9.
			mesh.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	if want_near:
		for label:String in ["WheelFL","WheelFR","WheelRL","WheelRR"]:
			var part:=shell.find_child(label,true,false) as Node3D
			if is_instance_valid(part):_wheels.append(part);_wheel_bases.append(part.basis)
		_roll(0.,_steer)
		if not is_instance_valid(driver) and spec.has("household_driver"):
			var resident:Dictionary=spec.household_driver
			var rig:=load("res://game/people/rigs/"+String(resident.art)+"_LOD1.scn") as PackedScene
			if rig:
				driver=Seat.new();body.add_child(driver);driver.setup(resident,rig,false)
				driver.position=Vector3(-.341,.45,.082) if model=="toyota_corolla_s_2012" else Vector3(-.36,.422,.005)
				if spec.has("traffic_profile"):
					# Household art is pelvis-centred; the profile stores the
					# *animation root* for the other, chair-capture skeleton.
					driver.position=RoadVehicles.vector(spec.traffic_profile.driver_base)+Vector3(0,.46,.46)
					if model=="daewoo_nexia":driver.position+=Vector3(0,-.045,.06)
				driver.rotation.y=PI;driver.set_meta(&"actor_id",resident.id);driver.freeze_cabin_pose()
				if model=="mercedes_c_class_w202":
					# Household seating otherwise leaves the shins straight down in the
					# road. Fit this left-hand drive footwell once, not every tick.
					_fit_w202_resident(driver.rig)
				if model=="lada_niva":
					# The real donor Niva's pedals and wheel are farther forward than the
					# generic household chair. Fit once while the cabin is materialized.
					_fit_niva_resident(driver.rig)
		elif not is_instance_valid(driver):
			driver=Driver.new();driver.name="ServiceDriver";driver.model_index=int(spec.driver_model)
			var cushion:=Vector3(-.341,.505,.082) if model=="toyota_corolla_s_2012" else Vector3(-.36,.446,.005)
			if spec.has("traffic_profile"):cushion=RoadVehicles.vector(spec.traffic_profile.driver_base)+Vector3(0,.51,.46)
			driver.transform=Cabin.frame(model,0,cushion)
			if dedicated:driver.transform=Transform3D(Basis(Vector3.UP,PI),Vector3(-.305,.363,-1.603) if role==&"clinic_transport" else Vector3(-.306,.030,-.598))
			driver.set_meta(&"actor_id",spec.driver_id);body.add_child(driver)
			if driver.ready_for_animation:
				driver.set_instant_vehicle_pose(true,true)
				if dedicated:
					# Pose once when the local cab is visible. Holding these
					# chassis-local bone angles needs no per-frame IK or RPC.
					var neutral_grips:Array[Basis]=[]
					var right_grip:=Vector3(-.272,1.369,-1.408) if role==&"clinic_transport" else Vector3(-.132,.919,-.450)
					var left_grip:=Vector3(-.551,1.369,-1.408) if role==&"clinic_transport" else Vector3(-.480,.919,-.450)
					driver.set_driving_pose(body.to_global(right_grip),body.to_global(left_grip),1.,.72,neutral_grips,false)
					driver.update_motion(.24,Vector3.ZERO,true,false,true,0.,false)
					if role==&"clinic_transport":
						_fit_forward_control_pose()
					else:
						# The IZH is a left-hand drive conventional cab. Use the
						# artist's tilted steering rim and its real footwell.
						var rig:Skeleton3D=driver.skeleton
						_pose_limb_once(rig,"L UpperArm","L Forearm","L Hand",left_grip,Vector3(.85,-.5,.15))
						_pose_limb_once(rig,"R UpperArm","R Forearm","R Hand",right_grip,Vector3(-.15,-.95,.15))
						_pose_limb_once(rig,"L Thigh","L Calf","L Foot",Vector3(-.446,.317,-.681),Vector3(0.,.65,-.85))
						_pose_limb_once(rig,"R Thigh","R Calf","R Foot",Vector3(-.264,.317,-.685),Vector3(0.,.65,-.85))
					driver.animator.pause()
	elif is_instance_valid(driver):
		Retire.detach(driver);driver.queue_free();driver=null
	return true

# The authored compact UAZ is a forward-control cab. It has a raised footwell,
# unlike the previous service pickup; solve the actual driver's pose exactly
# once against its real seat/steering anchors, without any frame callback.
func _fit_niva_resident(rig:Skeleton3D)->void:
	_pose_limb_once(rig,"L Thigh","L Calf","L Foot",Vector3(-.49,.498,-.67),Vector3(-.14,.85,-.75))
	_pose_limb_once(rig,"R Thigh","R Calf","R Foot",Vector3(-.26,.482,-.67),Vector3(.14,.85,-.75))
	_pose_limb_once(rig,"L UpperArm","L Forearm","L Hand",Vector3(-.51,.998,-.25),Vector3(-.65,-.72,.19))
	_pose_limb_once(rig,"R UpperArm","R Forearm","R Hand",Vector3(-.23,.998,-.25),Vector3(.65,-.72,.19))

func _fit_w202_resident(rig:Skeleton3D)->void:
	_pose_limb_once(rig,"L Thigh","L Calf","L Foot",Vector3(-.492,.365,-.652),Vector3(-.16,.85,-.78))
	_pose_limb_once(rig,"R Thigh","R Calf","R Foot",Vector3(-.254,.349,-.657),Vector3(.16,.85,-.78))
	# Hands have no per-frame controller; attach at either side of the actual
	# tilted steering rim, leaving the pelvis, height and root transform alone.
	_pose_limb_once(rig,"L UpperArm","L Forearm","L Hand",Vector3(-.504,.851,-.422),Vector3(-.65,-.72,.19))
	_pose_limb_once(rig,"R UpperArm","R Forearm","R Hand",Vector3(-.246,.851,-.422),Vector3(.65,-.72,.19))

func _fit_forward_control_pose()->void:
	var rig:Skeleton3D=driver.skeleton
	_pose_limb_once(rig,"L UpperArm","L Forearm","L Hand",Vector3(-.551,1.369,-1.408),Vector3(.85,-.5,.15))
	_pose_limb_once(rig,"R UpperArm","R Forearm","R Hand",Vector3(-.272,1.369,-1.408),Vector3(-.15,-.95,.15))
	_pose_limb_once(rig,"L Thigh","L Calf","L Foot",Vector3(-.425,.892,-1.59),Vector3(0.,.65,-.85))
	_pose_limb_once(rig,"R Thigh","R Calf","R Foot",Vector3(-.225,.892,-1.60),Vector3(0.,.65,-.85))

func _pose_limb_once(rig:Skeleton3D,a_name:String,b_name:String,c_name:String,goal:Vector3,pole_car:Vector3)->void:
	var a:=rig.find_bone("Bip01 "+a_name);var b:=rig.find_bone("Bip01 "+b_name);var c:=rig.find_bone("Bip01 "+c_name)
	if mini(a,mini(b,c))<0:return
	var upper:=rig.get_bone_global_pose(a);var bend:=rig.get_bone_global_pose(b);var tip:=rig.get_bone_global_pose(c)
	var target:=rig.to_local(body.to_global(goal))
	var direction:Vector3=(target-upper.origin).normalized()
	var pole:Vector3=(rig.global_basis.inverse()*body.global_basis*pole_car).normalized()
	var l1:=upper.origin.distance_to(bend.origin);var l2:=bend.origin.distance_to(tip.origin)
	var d:=clampf(upper.origin.distance_to(target),absf(l1-l2)+.002,l1+l2-.002)
	var axis:Vector3=(pole-direction*pole.dot(direction)).normalized()
	var along:=(l1*l1-l2*l2+d*d)/(2.*d)
	var desired:Vector3=upper.origin+direction*along+axis*sqrt(maxf(l1*l1-along*along,0.))
	upper.basis=Basis(Quaternion((bend.origin-upper.origin).normalized(),(desired-upper.origin).normalized()))*upper.basis
	rig.set_bone_global_pose(a,upper)
	bend=rig.get_bone_global_pose(b)
	var adjusted:=rig.get_bone_global_pose(c)
	bend.basis=Basis(Quaternion((adjusted.origin-bend.origin).normalized(),(target-bend.origin).normalized()))*bend.basis
	rig.set_bone_global_pose(b,bend)
	adjusted=rig.get_bone_global_pose(c)
	adjusted.basis=tip.basis
	rig.set_bone_global_pose(c,adjusted)

static func attach_grounding(chassis:Node3D,offset_y:float,shape_name:String="opel_astra_g")->void:
	# Traffic artwork has shadows disabled: keep its dozens of material
	# surfaces out of the shadow passes. This single opaque low-cost caster
	# is fitted offline to this model's real roof, body and four wheels.
	# It participates only in the engine's shadow map, NOT the main image,
	# collision, seats or reflections. The existing contact plane is retained.
	var id:=SOLAR_HULLS.find_item_by_name(shape_name)
	if id>=0:
		var hull:=MeshInstance3D.new();hull.name="TrafficShadowShape"
		hull.mesh=SOLAR_HULLS.get_item_mesh(id)
		hull.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		hull.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
		# Beyond the largest existing 80 m sun cascade plus a vehicle length.
		hull.visibility_range_end=88.;hull.visibility_range_end_margin=3.
		chassis.add_child(hull)
	var patch:=MeshInstance3D.new();patch.name="GroundContactShade";patch.mesh=GROUND_MESH
	patch.position.y=offset_y;patch.visibility_range_end=40.
	patch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;chassis.add_child(patch)

func _decorate()->void:
	attach_grounding(body,.016 if role==&"western_shared_taxi" or str(role).begins_with("regional_") else .047, String(role) if WORK_SCENES.has(role) else String(spec.get("model","opel_astra_g")))
	# Original door strip, Cyrillic lettering, four small wheel-safe extents;
	# never load another car texture or place a real-world emergency emblem.
	if not str(spec.label).is_empty():
		var ink:=StandardMaterial3D.new();ink.albedo_color=Color(spec.stripe);ink.roughness=.65
		var stripe:=BoxMesh.new();stripe.size=Vector3(.013,.092,1.48);stripe.material=ink
		for side:float in [-1.,1.]:
			if not WORK_SCENES.has(role):
				var band:=MeshInstance3D.new();band.name="ServiceStripe";band.mesh=stripe
				band.position=Vector3(side*.843,.797,.08)
				band.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;body.add_child(band)
			var text:=Label3D.new();text.text=str(spec.label);text.font_size=52
			text.pixel_size=.00144;text.outline_size=1;text.modulate=Color.WHITE
			text.position=Vector3(side*.852,.801,.06)
			if WORK_SCENES.has(role):text.position=Vector3(side*.769,1.052,.32) if role==&"clinic_transport" else Vector3(side*.754,1.22,.94)
			if role==&"clinic_transport":text.modulate=Color("#153e39");text.pixel_size=.0021
			text.rotation.y=side*PI*.5
			text.visibility_range_end=27.;text.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;body.add_child(text)
	# Brake indicators are unlit surfaces, not real lights: no new lights or shadows.
	var red:=StandardMaterial3D.new();red.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	red.albedo_color=Color("#ff6551");var lens:=BoxMesh.new()
	lens.size=Vector3(.19,.048,.014);lens.material=red
	for side:float in [-1.,1.]:
		var m:=MeshInstance3D.new();m.mesh=lens;m.position=Vector3(side*.66,.74,2.004)
		if WORK_SCENES.has(role):
			lens.size=Vector3(.090,.060,.008)
			m.position=Vector3(side*.652,.484,1.875)
			if role==&"clinic_transport":
				lens.size=Vector3(.070,.060,.007)
				m.position=Vector3(side*.681,.905,1.999)
		if spec.has("traffic_profile"):
			var tail:=RoadVehicles.vector(spec.traffic_profile.brake_lamp)
			m.position=Vector3(side*tail.x,tail.y,tail.z)
			if spec.get("model","")=="lada_niva":lens.size=Vector3(.095,.045,.010)
		m.visible=false;m.visibility_range_end=29.;m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(m);_lamps.append(m)

func _braking(on:bool)->void:
	if _lamp_state==on:return
	_lamp_state=on
	for m in _lamps:m.visible=on

func _roll(step:float,steer:float)->void:
	_steer=steer
	_phase=fmod(_phase+step/_radius,TAU)
	for i in _wheels.size():
		_wheels[i].basis=(Basis(Vector3.UP,steer) if i<2 else Basis.IDENTITY)*Basis(Vector3.RIGHT,-_phase)*_wheel_bases[i]

func retire()->void:
	# This vehicle is leaving its local or replicated service, not just moving
	# from the detailed shell to the far shell. Do not wait for _exit_tree.
	if is_instance_valid(body):Retire.detach(body)
	shell=null;driver=null;body=null;_wheels.clear();_wheel_bases.clear();_lamps.clear()
