extends "res://qa/yozgand_world_physics_stress.gd"
## Real Kamol + authored Corolla/Astra meshes. Do not interpret this as
## attribution of any unrelated native bridge/RTC/render thread fault.
const TransitSkin:=preload("res://game/yozgand/panj_service_skin.gd")
const Day:=preload("res://game/yozgand/regional_traffic_day.gd")
func run()->void:
	var graphical:=DisplayServer.get_name()!="headless"
	if graphical:RenderingServer.set_render_loop_enabled(false)
	var isolate:bool="--isolated" in OS.get_cmdline_user_args()
	var visual:RefCounted
	if isolate:
		world=Node3D.new();root.add_child(world)
		actor=CharacterBody3D.new();world.add_child(actor)
		var cam:=Camera3D.new();world.add_child(cam);cam.position=Vector3(7.,1.25,-4.1);cam.look_at(Vector3(4.,.91,-2.));cam.make_current()
		var sun:=DirectionalLight3D.new();world.add_child(sun);sun.rotation_degrees=Vector3(-38,-41,0)
		visual=preload("res://game/yozgand/fleet/runtime/stage/stage_visual.gd").new()
		check(visual.models.has("opel_astra_g") and visual.models.has("toyota_corolla_s_2012"),"original native fleet registry, independent renderer-only scene")
	else:
		if not check(await mount_solo(),"real Solo resource registry mounted"):quit(1);return
		visual=game.session.fleet.visual
	var m:=0;var ticks_seen:=0;var first_person_surplus:=0;var residual:=0
	for pass_i in 3:
		for style:int in [1,3]:
			var spec:Dictionary=Day.PRESETS[style].duplicate()
			var body:=Node3D.new();world.add_child(body);body.global_position=actor.global_position+Vector3(4.,0.,-2.)
			var skin:=TransitSkin.new()
			if not check(skin.mount(body,visual,spec.role,spec),"real far paint available"):quit(1);return
			for j in 4:
				skin.set_detail(true);await physics_frame
				var driver:Node3D=skin.driver
				var live_meshes:=driver.find_children("*","MeshInstance3D",true,false)
				if not driver.ready_for_animation or live_meshes.size()==0:residual+=1
				if is_instance_valid(driver.arms):first_person_surplus+=1
				var original_id:=driver.get_instance_id()
				var pinned:=0
				skin.set_detail(false)
				for child:MeshInstance3D in live_meshes:
					if child.mesh==null and child.has_meta("_transit_retiring_dependencies"):pinned+=1
				if pinned!=live_meshes.size() or not driver.is_queued_for_deletion():residual+=1
				m+=pinned
				await process_frame;await process_frame
				if is_instance_id_valid(original_id):residual+=1
				ticks_seen+=1
				if graphical and j%2==0:RenderingServer.force_draw(false,1./60.)
			skin.set_detail(true);await physics_frame
			var g:Node3D=skin.driver;var body_id:=body.get_instance_id()
			skin.retire()
			for mesh:MeshInstance3D in g.find_children("*","MeshInstance3D",true,false):
				if mesh.mesh!=null:residual+=1
			body.queue_free();await process_frame;await process_frame
			if is_instance_id_valid(body_id):residual+=1
	check(ticks_seen==24 and m>=24 and residual==0,"every replaced rig releases its renderer base before queued deletion; no live owner left")
	check(first_person_surplus==0,"neither guest nor traffic driver allocates the player's separate first-person arm rig")
	if isolate:world.queue_free()
	else:game.return_to_menu()
	await ticks(12)
	if graphical:RenderingServer.force_draw(false,1./60.)
	print("TRANSIT_RIG_RETIRE ",{"cycles":ticks_seen,"skinned_meshes_pinned":m,"stale":residual,"extra_arm_rigs":first_person_surplus,"graphics":graphical,"isolated_renderer":isolate})
	print("TRANSIT_SKIN_LIFECYCLE ",checks-failures,"/",checks);quit(0 if failures==0 else 1)
