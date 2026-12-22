extends Node
## QA-only boot scene, excluded by the production export. Nothing injected into
## the live app, no screenshot readback, telemetry or network/file ID collection.
const SPEC:=preload("res://qa/yozgand_perf/checkpoints.json")
const SOURCES:=["game/main.tscn","game/yozgand/visit.gd","game/yozgand/visit_lighting.gd",
	"game/yozgand/region_atmosphere.gd","game/yozgand/yozgand_real.gd",
	"game/yozgand/yozgand_real.tscn","game/yozgand/route.json","game/yozgand/panj_civic_arrival.gd"]
const STAGE_SOURCES:="res://__qa_private_visit/stage_sources.json"
const REPORT:="user://orom-private-visit-perf.json"
var headless:=false
var measure_interrupted:=false
var measuring:=false
var game:Node3D
var visit:CanvasLayer
var player:CharacterBody3D
var area:Node3D
var view:SubViewport
var rows:Array[Dictionary]=[]
var issues:=PackedStringArray()
var lifecycle:={}
var samples_limit:=0
var warm_limit:=0

func _ready()->void:
	headless=DisplayServer.get_name()=="headless"
	warm_limit=int(SPEC.data.warm_draws)
	samples_limit=int(SPEC.data.timed_intervals)
	# QA numeric run only: no rendering or fake fixed-step timing samples.
	if headless: RenderingServer.render_loop_enabled=false
	run.call_deferred()

func _notification(what:int)->void:
	if measuring and (what==NOTIFICATION_APPLICATION_FOCUS_OUT or what==NOTIFICATION_APPLICATION_PAUSED):
		measure_interrupted=true

func check(ok:bool,message:String)->bool:
	if not ok:
		issues.append(message)
		printerr("PRIVATE_VISIT_QA_FAIL ",message)
	return ok

func ticks(n:int)->void:
	for i in n: await get_tree().physics_frame

func vec(v:Vector3)->Array:
	return [v.x,v.y,v.z]

func camera_snapshot()->Dictionary:
	var c:Camera3D=player.camera
	return {"position_m":vec(c.global_position),"forward":vec(-c.global_basis.z),"up":vec(c.global_basis.y),
		"fov_degrees":c.fov,"near_m":c.near,"far_m":c.far,"third_person":not player.first_person,
		"stock_view_active":view.get_camera_3d()==c and player.get_viewport()==view and area.get_viewport()==view,
		"feet_m":vec(player.global_position),"grounded":player.is_on_floor()}

func run()->void:
	var start_usec:=Time.get_ticks_usec()
	var source:PackedScene=load("res://game/main.tscn")
	if not check(source!=null,"Missing stock main scene"):finish();return
	game=source.instantiate()
	game.inspection=true
	get_tree().root.add_child(game)
	await ticks(8)
	var before:Vector3=game.player.global_position
	var saves_before:int=game.world_save.saves
	lifecycle["main_init_wall_ms"]=float(Time.get_ticks_usec()-start_usec)/1000.
	game._toggle_settings()
	visit=game.yozgand_visit
	if not check(game.settings_panel.is_visible_in_tree() and is_instance_valid(visit.start_button),"Missing Settings → private Visit action"):finish();return
	var open_usec:=Time.get_ticks_usec()
	visit.start_button.pressed.emit()
	for i in 900:
		if visit.active():break
		if Time.get_ticks_usec()-open_usec>90_000_000:break
		await get_tree().process_frame
	if not check(visit.active(),"Private Visit did not open"):finish();return
	lifecycle["settings_to_active_wall_ms"]=float(Time.get_ticks_usec()-open_usec)/1000.
	player=visit.visitor;area=visit.world;view=visit.viewport
	if not check(is_instance_valid(area) and area.build_ok and is_instance_valid(view) and is_instance_valid(player),"Production district not mounted"):finish();return
	var lights:Node=visit.layer_ui.get_node_or_null("DistrictLightingPreview")
	var engine_main_paused:bool=game.process_mode==Node.PROCESS_MODE_DISABLED and not game.visible
	if not check(engine_main_paused and player.get_world_3d()!=game.player.get_world_3d(),"Visit is not isolated from old main world"):finish();return
	var day:int=SPEC.data.day_preset
	if not check(is_instance_valid(lights) and lights.mode==day and not lights.torch.visible,"Private Visit did not start in stock daylight"):finish();return
	lifecycle["main_disabled_during_visit"]=engine_main_paused
	lifecycle["panj_cold_initial"]=not area.panj.built
	lifecycle["quality_tier"]=int(game.settings.quality)
	lifecycle["max_fps_cap"]=Engine.max_fps
	lifecycle["widget_hud_visible"]=visit.visit_controls.hud_visible
	lifecycle["viewport_px"]=[view.size.x,view.size.y]
	lifecycle["window_px"]=[get_window().size.x,get_window().size.y]
	lifecycle["viewport_3d_scale"]=view.scaling_3d_scale
	lifecycle["viewport_scaling_mode"]=view.scaling_3d_mode
	lifecycle["route_length_m"]=area.corridor.length_m
	lifecycle["main_initial_save_count"]=saves_before
	for site:Dictionary in SPEC.data.checkpoints:
		if not await place(site):
			check(false,"Failed declared checkpoint: "+str(site.id));break
		var shot:=camera_snapshot()
		if not check(shot.stock_view_active and shot.grounded and shot.third_person and area.valid_visit_position(player.global_position),"Invalid stock camera, player footing or visit membership: "+str(site.id)):break
		var row:Dictionary={"id":site.id,"pose_recipe":site.pose,"reference":site.reference,
			"camera_before":shot,"scene":scene_state(),"render":null}
		if not headless:row.render=await sample_render(site.id)
		row.camera_after=camera_snapshot()
		var old:Vector3=Vector3(shot.position_m[0],shot.position_m[1],shot.position_m[2])
		var old_forward:Vector3=Vector3(shot.forward[0],shot.forward[1],shot.forward[2])
		row.camera_drift_m=old.distance_to(player.camera.global_position)
		row.camera_forward_dot=old_forward.dot(-player.camera.global_basis.z)
		check(row.camera_drift_m<.055 and row.camera_forward_dot>.999 and row.camera_after.grounded and row.camera_after.stock_view_active,"Camera drift, focus or support changed: "+str(site.id))
		rows.append(row)
	visit.back_button.pressed.emit()
	await ticks(3)
	lifecycle["restored_original_world"]=not visit.active() and game.visible and game.player.global_position.distance_to(before)<.25
	lifecycle["main_final_save_count"]=int(game.world_save.saves)
	check(lifecycle.restored_original_world and saves_before==game.world_save.saves and not game.world_save.enabled,
		"Inspection return or save isolation failed")
	finish()

func place(site:Dictionary)->bool:
	if site.pose=="stock_spawn":
		await ticks(int(SPEC.data.headless_settle_physics_ticks))
		return player.global_position.distance_to(area.get_node("VisitSpawn").global_position)<.6
	var target:Vector3
	var at_yaw:=0.
	if site.pose=="corridor_route":
		var route:Node3D=area.corridor
		target=route.point_at(float(site.station_m))
		var tangent:Vector3=route.point_at(float(site.station_m)+float(site.look_ahead_m))-target
		at_yaw=atan2(-tangent.x,-tangent.z)
	elif site.pose=="panj_plaza":
		var pad:Node3D=area.panj
		var xyz:Array=site.local_xyz
		target=pad.to_global(Vector3(xyz[0],xyz[1],xyz[2]))
		at_yaw=pad.rotation.y
		area.set_visit_focus(target)
		var start_usec:=Time.get_ticks_usec()
		for i in 150:
			if pad.built or Time.get_ticks_usec()-start_usec>50_000_000:break
			await get_tree().process_frame
		lifecycle["panj_stage_wall_ms_after_disclosed_placement"]=float(Time.get_ticks_usec()-start_usec)/1000.
		if not (pad.built and pad.gates.size()==6 and pad.art.size()==6):return false
	else:return false
	area.set_visit_focus(target)
	await ticks(3)
	var q:=PhysicsRayQueryParameters3D.create(target+Vector3.UP*.9,target-Vector3.UP*.7,1,[player.get_rid()])
	var hit:=player.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or (hit.normal as Vector3).y<.76:return false
	player.global_position=hit.position+Vector3.UP*.10
	player.last_safe_position=player.global_position
	player.velocity=Vector3.ZERO
	player.controls.move_vector=Vector2.ZERO
	player.yaw=at_yaw
	player.pitch=-.13
	await ticks(int(SPEC.data.headless_settle_physics_ticks))
	return player.is_on_floor()

func scene_state()->Dictionary:
	var counts:Dictionary={}
	for cls:String in ["MeshInstance3D","MultiMeshInstance3D","Light3D","CollisionObject3D"]:
		counts[cls]=view.find_children("*",cls,true,false).size()
	var b:=int(Performance.get_monitor(Performance.MEMORY_STATIC))
	return {"resident_nodes_by_type":counts,"node_counts_are_not_visibly_drawn_surfaces":true,
		"process_godot_static_memory_bytes":b if b>0 else null,
		"panj_stage_built":area.panj.built,"panj_gates":area.panj.gates.size()}

func stats(source:PackedFloat64Array)->Dictionary:
	var sorted:=source.duplicate();sorted.sort()
	var n:=sorted.size()
	return {"n":n,"min":sorted[0],"p50":sorted[ceili(.50*n)-1],"p95":sorted[ceili(.95*n)-1],"max":sorted[n-1]}

func sample_render(id:String)->Variant:
	measure_interrupted=false
	measuring=true
	for i in warm_limit:await RenderingServer.frame_post_draw
	var ms:=PackedFloat64Array()
	var draws:=PackedFloat64Array()
	var prims:=PackedFloat64Array()
	var objects:=PackedFloat64Array()
	# Preallocate the arrays individually: ordinary frame collection does not
	# allocate dictionaries, ask for pixels or print until the batch ends.
	ms.resize(samples_limit);draws.resize(samples_limit);prims.resize(samples_limit);objects.resize(samples_limit)
	await RenderingServer.frame_post_draw
	var previous:=Time.get_ticks_usec()
	for i in samples_limit:
		await RenderingServer.frame_post_draw
		var now:=Time.get_ticks_usec()
		ms[i]=float(now-previous)/1000.
		previous=now
		draws[i]=view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
		prims[i]=view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
		objects[i]=view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_OBJECTS_IN_FRAME)
	measuring=false
	if not check(not measure_interrupted and draws[0]>0 and prims[0]>0 and ms[0]>0,
			"Zero render counters or focus interruption: "+id):return null
	return {"frame_post_draw_wall_interval_ms":stats(ms),"viewport_visible_draw_calls":stats(draws),
		"viewport_visible_primitives":stats(prims),"viewport_visible_objects":stats(objects),
		"not_gpu_or_display_present_timing":true,"warm_frames":warm_limit}

func finish()->void:
	var adapter:=RenderingServer.get_video_adapter_name()
	var lower:=adapter.to_lower()
	var software:=lower.contains("llvmpipe") or lower.contains("lavapipe") or lower.contains("swiftshader") or lower.contains("softpipe")
	var kind:="numeric_headless" if headless else "software_render" if software else "android_runtime_unverified_device" if OS.has_feature("android") else "desktop_runtime_unverified_device"
	var digest:={}
	var manifest_digest:=""
	var hash_kind:="read_from_checkout"
	# Android export may remap GDScript to compiled resources; these are digests
	# of input source from the short-lived QA staging copy, not APK signatures.
	if FileAccess.file_exists(STAGE_SOURCES):
		var stage:Variant=JSON.parse_string(FileAccess.get_file_as_string(STAGE_SOURCES))
		if stage is Dictionary:
			hash_kind="qa_staging_source_receipt"
			digest=stage.get("source_sha256",{})
			manifest_digest=str(stage.get("manifest_sha256",""))
	if hash_kind=="read_from_checkout":
		manifest_digest=FileAccess.get_sha256("res://qa/yozgand_perf/checkpoints.json")
		for path:String in SOURCES:
			digest[path]=FileAccess.get_sha256("res://"+path)
	check(digest.size()==SOURCES.size() and manifest_digest.length()==64,"Missing build source fingerprints")
	var passed:=rows.size()==SPEC.data.checkpoints.size() and issues.is_empty()
	var result:={"schema":"orom.private_visit_perf.v1","passed":passed,"scope":"Opt-in QA settings entry and three static daytime checkpoints using the private district camera. Placements are not traversal or active-driving evidence.",
		"mode":kind,"platform":OS.get_name(),"display_server":DisplayServer.get_name(),
		"renderer":null if headless else RenderingServer.get_current_rendering_method(),"adapter":null if headless else adapter,
		"physical_handset_verified":false,"gpu_time_measured":false,"engine":Engine.get_version_info().string,
		"lifecycle":lifecycle,"expected_samples_per_checkpoint":0 if headless else samples_limit,
		"source_sha256":digest,"hash_kind":hash_kind,"manifest_sha256":manifest_digest,
		"checkpoints":rows,"issues":issues}
	var f:=FileAccess.open(REPORT,FileAccess.WRITE)
	if f==null:
		printerr("PRIVATE_VISIT_QA_WRITE_FAILED ",FileAccess.get_open_error());get_tree().quit(3);return
	f.store_string(JSON.stringify(result,"  ")+"\n");f.close()
	print("PRIVATE_VISIT_QA ", "PASS" if passed else "FAIL"," mode=",kind," rows=",rows.size()," output=",ProjectSettings.globalize_path(REPORT))
	get_tree().quit(0 if passed else 1)
