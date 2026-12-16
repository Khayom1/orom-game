extends SceneTree
## Performs the released 60 Hz control/visual sync path on eight rigid cars, headless.
const Vehicle := preload("res://runtime/stage/stage_vehicle.gd")
const Catalog := preload("res://runtime/stage/stage_visual.gd")
const LabGlbCatalog := preload("res://glb_lab_catalog.gd")
const Condition := preload("res://runtime/condition/vehicle_condition.gd")
const Cue := preload("res://runtime/condition/exterior_cue.gd")
const DT := 1.0 / 60.0
const WHEELS := ["front_left","front_right","rear_left","rear_right"]
const MODELS := ["opel_astra_g","mercedes_s_class_1999","lada_niva_4x4","toyota_prado_120","vaz_2107","vaz_2110","vaz_2106","daewoo_nexia"]
const LOADED_FRAME_COUNT := 610
const MARKS := [0,29,43,68,90,102,137,163,190,210,250,275,291,331,360,385,417,460,485,527,559,609]

class Bay:
	var instance: Vehicle
	var model := ""
	var angle := [0.0,0.0,0.0,0.0]
	var turns := 0
	var switches := 0
	var roll_positive := 0
	var roll_negative := 0
	var steer_positive := 0
	var steer_negative := 0
	var near_motion := 0
	var far_motion := 0
	var far := false
	var prev_sample := -1
	var mark: Array = []
	var trace := HashingContext.new()
	var cue_states: Array = []
	var prev_fuel := -1
	var burn_ml := 0
	var fail_safe_input_count := 0

var errors: Array[String] = []
var checks := 0
var bays: Array[Bay] = []
var control := ""
var mode := ""
var native_backend := ""
var car_store := Condition.new()

func _initialize() -> void:
	call_deferred("exercise")

func gate(ok: bool, code: String) -> void:
	checks+=1
	if not ok and not errors.has(code):
		errors.append(code)
		printerr("LR130_GUARD_FAIL ", code)

func q(v: float, quant := 100000.0) -> int:
	return roundi(v*quant)

func v3(v: Vector3) -> Array:
	return [q(v.x),q(v.y),q(v.z)]

func rgba8(c: Color) -> Array:
	return [roundi(c.r*255.0),roundi(c.g*255.0),roundi(c.b*255.0),roundi(c.a*255.0)]

func road(parent: Node3D) -> void:
	var d := StaticBody3D.new()
	d.collision_layer=1
	d.collision_mask=0
	d.position=Vector3(0,-0.5,-50)
	d.set_meta(&"road_surface","dry_asphalt")
	var form := BoxShape3D.new()
	form.size=Vector3(24,1,160)
	var col := CollisionShape3D.new()
	col.shape=form
	d.add_child(col)
	parent.add_child(d)

func spawn(row: Dictionary, catalog: RefCounted) -> void:
	var b := Bay.new()
	b.model = row.model_key
	b.instance=Vehicle.new()
	gate(b.instance.init_stage(row,catalog,car_store) and b.instance.trim_id==row.trim_id,"exact_visual_and_trim_join")
	if errors.has("exact_visual_and_trim_join"):
		b.instance.free()
		return
	gate(b.trace.start(HashingContext.HASH_SHA256)==OK,"trace_hash_start")
	var holder := Node3D.new()
	holder.name="Bay_"+b.model
	holder.position.x=float(bays.size())*31.0
	road(holder)
	b.instance.position.y=b.instance.get_spawn_origin_height_m()+0.01
	holder.add_child(b.instance)
	root.add_child(holder)
	bays.append(b)

func telemetry(frame: int,id: int,zone: String,dv: int) -> Dictionary:
	return {"frame":frame,"distance_mm":0,"ignition":false,"powered":false,"hard_brake":false,"load_bp":0,
		"roughness_bp":0,"coolant_deci_c":180,"overrev":false,"towed":false,"impact_id":id,
		"impact_delta_v_mm_s":dv,"impact_zone":zone}

func cue_snapshot(c: Cue) -> Dictionary:
	var panels: Array[String]=[]
	for z in Cue.ZONES:
		if (c.panels[z] as MeshInstance3D).visible:
			panels.append(z)
	return {"variant":c.painted,"zone":c.active_zone,"paint_rgba8":rgba8(c.body_material.albedo_color),"shown":panels}

func cue_check(b: Bay) -> void:
	var store := Condition.new()
	var id := "lr130_cue_"+b.model
	var created: Dictionary=store.create_vehicle_for_trim(id,b.model,b.instance.trim_id)
	gate(created.get("ok")==true,"cue_exact_trim_fixture")
	var cue := Cue.new()
	root.add_child(cue)
	var zones := ["none","front","side","rear"]
	var variants := ["clean","light","moderate","severe"]
	var dv := [0,8200,11200,12500]
	for n in range(4):
		if n>0:
			var pulse := telemetry(n,n,zones[n],dv[n])
			var accepted: Dictionary = store.tick_vehicle(id,pulse)
			gate(accepted.get("ok")==true,"condition_effect_sequence")
			var before := store.project_vehicle(id)
			var denied: Dictionary = store.tick_vehicle(id,pulse)
			gate(denied.get("ok")==false and denied.get("code")=="FRAME"
				and store.project_vehicle(id)==before,"condition_stale_tick_denied_without_mutation")
		var view := store.project_vehicle(id)
		var feed := view.duplicate(true)
		if control=="cue_variant" and bays[0]==b and n==2:
			feed.visible_damage="light"
		gate(cue.apply_view(feed),"condition_cue_accept_view")
		var snap := cue_snapshot(cue)
		var panel := [] if n==0 else [zones[n]]
		gate(snap.variant==variants[n] and snap.zone==zones[n] and snap.shown==panel
			and snap.paint_rgba8==rgba8(Cue.COLORS[variants[n]]),"condition_cue_state")
		var bad := feed.duplicate(true)
		bad.damage_zone="unsupported_panel"
		gate(not cue.apply_view(bad) and cue_snapshot(cue)==snap,"condition_bad_cue_becomes_noop")
		snap["condition_frame"]=view.get("frame")
		snap["condition_revision"]=view.get("revision")
		snap["body_bp"]=view.get("condition",{}).get("components",{}).get("body")
		snap["drive_permission"]=view.get("drive_permission")
		b.cue_states.append(snap)
	cue.queue_free()

func drive_at(t: int) -> Dictionary:
	if t<29:
		return {"throttle":0.0,"brake":0.70,"steer":0.0,"park":true,"rain":0.0}
	if t<126:
		return {"throttle":0.63,"brake":0.0,"steer":0.37,"park":false,"rain":0.1}
	if t<221:
		return {"throttle":0.58,"brake":0.0,"steer":-0.41,"park":false,"rain":0.15}
	if t<333:
		return {"throttle":0.0,"brake":0.82,"steer":0.0,"park":false,"rain":0.0}
	if t<455:
		return {"throttle":-0.60,"brake":0.0,"steer":-0.32,"park":false,"rain":0.0}
	if t<526:
		return {"throttle":-0.46,"brake":0.0,"steer":0.29,"park":false,"rain":0.0}
	return {"throttle":0.0,"brake":0.82,"steer":0.0,"park":true,"rain":0.0}

func sample(b: Bay,t: int) -> void:
	var c := b.instance
	var o := c.observed()
	var stats: Dictionary = c.get_telemetry()
	var slots: Array = stats.get("wheels",[])
	gate(o.get("hold","")=="","published_stage_has_no_hold")
	gate(int(o.get("sample",-1))==b.prev_sample+1,"condition_frame_increments_once")
	b.prev_sample=int(o.get("sample",-1))
	var ve := c.get_node_or_null("FleetVisual") as Node3D
	gate(ve!=null and ve.get_node_or_null("DetachedDriverSeat") is Marker3D,"driver_socket_present")
	if ve==null or slots.size()!=4:
		gate(false,"native_four_wheel_report")
		return
	var select_far := floori(float(t)/17.0)%2==1
	var scheduled_swap := select_far!=b.far
	var per_wheel := []
	var before_swap := []
	for w in WHEELS:
		var roll := c.get_node(w+"/Roll") as Node3D
		before_swap.append(roll.transform)
	c.far_visual(select_far)
	if scheduled_swap:
		b.switches+=1
		if b==bays[0] and b.switches==5 and control=="reset_roll":
			(c.get_node(WHEELS[0]+"/Roll") as Node3D).rotation.x=0.0
		if b==bays[0] and b.switches==5 and control=="far_wheel_offset":
			(c.get_node(WHEELS[0]+"/Roll/FarWheel") as Node3D).position.x+=0.03
	for i in range(4):
		var roll := c.get_node(WHEELS[i]+"/Roll") as Node3D
		gate(roll.transform.is_equal_approx(before_swap[i]),"lod_switch_does_not_reset_phase")
	b.far=select_far
	if t%31==22:
		# Package/LOD polling itself may not integrate arbitrary input-time spikes.
		c.sync_visual_wheels(0.25)
		for i in range(4):
			gate((c.get_node(WHEELS[i]+"/Roll") as Node3D).transform.is_equal_approx(before_swap[i]),
				"out_of_band_visual_dt_noop")
		b.fail_safe_input_count+=1
	c.sync_visual_wheels(DT)
	gate((ve.get_node("NearBody") as MeshInstance3D).visible!=select_far
		and (ve.get_node("FarBody") as MeshInstance3D).visible==select_far
		and (ve.get_node("Interior") as MeshInstance3D).visible!=select_far,"lod_body_cabin_visibility")
	for i in range(4):
		var slot: Dictionary=slots[i]
		var hub := c.get_node(WHEELS[i]) as Node3D
		var roll := hub.get_node("Roll") as Node3D
		var near := roll.get_node("NearWheel") as MeshInstance3D
		var far := roll.get_node("FarWheel") as MeshInstance3D
		var steer := float(slot["steer_rad"])
		var omega := float(slot["omega_rad_s"])
		var next := float(b.angle[i])-omega*DT
		if next<0.0 or next>=TAU:
			b.turns+=1
		b.angle[i]=fposmod(next,TAU)
		gate(absf(angle_difference(roll.rotation.x,float(b.angle[i])))<0.00002,"physical_omega_roll_phase")
		gate(absf(angle_difference(hub.rotation.y,-steer))<0.00002,"physical_steering_pose")
		gate(hub.position.is_equal_approx(slot["center_local_m"]),"native_wheel_contact_center")
		gate(near.visible!=select_far and far.visible==select_far and near.get_parent()==far.get_parent(),"lod_wheel_exclusive_shared_hub")
		gate(near.transform.is_equal_approx(far.transform)
			and near.global_transform.is_equal_approx(far.global_transform),"lod_wheel_common_pose")
		gate(near.skin==null and far.skin==null and near.mesh.get_blend_shape_count()==0 and far.mesh.get_blend_shape_count()==0,
			"vehicle_wheel_is_rigid_not_character_skin")
		b.roll_positive+=int(omega>0.3)
		b.roll_negative+=int(omega< -0.3)
		if i<2:
			b.steer_positive+=int(steer>0.04)
			b.steer_negative+=int(steer< -0.04)
		b.near_motion+=int(absf(omega)>0.3 and near.visible)
		b.far_motion+=int(absf(omega)>0.3 and far.visible)
		per_wheel.append([q(steer),q(omega),q(float(b.angle[i])),v3(hub.position),slot["grounded"]])
	var fuel := int(o.get("fuel_ml",-1))
	if b.prev_fuel>=0:
		gate(fuel<=b.prev_fuel and fuel>=0,"drive_condition_fuel_monotonic")
		b.burn_ml+=b.prev_fuel-fuel
	b.prev_fuel=fuel
	var snap := [t,select_far,drive_at(t),o.get("sample"),o.get("condition_revision"),fuel,o.get("odometer_mm"),
		o.get("drive_permission"),o.get("gear"),q(float(o.get("forward_speed_m_s"))),q(float(o.get("engine_rpm"))),
		q(float(o.get("audio_load"))),q(float(o.get("audio_overrun"))),q(float(o.get("applied_total_wheel_nm"))),
		v3(c.seat_marker_local()),per_wheel]
	gate(b.trace.update((JSON.stringify(snap)+"\n").to_utf8_buffer())==OK,"trace_hash_update")
	if t in MARKS:
		b.mark.append(snap)

func exercise() -> void:
	var input := OS.get_cmdline_user_args()
	mode=input[0] if not input.is_empty() else "released"
	control=input[1] if input.size()>1 else ""
	if mode not in ["released","packed_lab","packed_runtime"] or control not in ["","reset_roll","far_wheel_offset","cue_variant"]:
		quit(3)
		return
	var roster: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/detached_registry.json"))
	var vision: RefCounted = LabGlbCatalog.new() if mode=="packed_lab" else Catalog.new()
	for name in MODELS:
		for row in roster.instances:
			if row.model_key==name:
				spawn(row,vision)
				break
	gate(bays.size()==MODELS.size(),"eight_exact_art_models")
	if bays.size()!=MODELS.size():
		quit(2)
		return
	for b in bays:
		cue_check(b)
	# Read the same physical input on all variants in each paired native run.
	await physics_frame
	await physics_frame
	native_backend=root.world_3d.direct_space_state.get_class()
	gate(native_backend=="JoltPhysicsDirectSpaceState3D","native_jolt")
	for b in bays:
		b.prev_sample=int(b.instance.observed().sample)
	for t in range(LOADED_FRAME_COUNT):
		var f := drive_at(t)
		for b in bays:
			gate(b.instance.request_control(f.throttle,f.brake,f.steer,f.park,f.rain),"control_request_accepted")
		await physics_frame
		for b in bays:
			sample(b,t)
		if not errors.is_empty() and not control.is_empty():
			break
	var out := {}
	for b in bays:
		if control.is_empty():
			gate(b.roll_positive>20 and b.roll_negative>20 and b.steer_positive>20 and b.steer_negative>20,"per_trim_bidirectional_roll_and_steer")
			gate(b.turns>4 and b.near_motion>20 and b.far_motion>20 and b.switches>=30,"motion_across_many_real_lod_switches")
			gate(b.burn_ml>0,"condition_observed_fuel_use")
		out[b.model]={"trim_id":b.instance.trim_id,"samples":b.mark,"rgb_damage_projection":b.cue_states,
			"trace_sha256":b.trace.finish().hex_encode(),"positive_roll_samples":b.roll_positive,
			"negative_roll_samples":b.roll_negative,"positive_steer_samples":b.steer_positive,
			"negative_steer_samples":b.steer_negative,"phase_wraps":b.turns,"near_moving_samples":b.near_motion,
			"far_moving_samples":b.far_motion,"lod_switches":b.switches,"invalid_dt_rejects":b.fail_safe_input_count,"fuel_burn_ml":b.burn_ml}
	print("LR130_SEQUENCE ",JSON.stringify({"mode":mode,"control":control,"backend":native_backend,
		"checks":checks,"scheduled_frames":LOADED_FRAME_COUNT,"errors":errors,"models":out}))
	quit(0 if errors.is_empty() else 2)
