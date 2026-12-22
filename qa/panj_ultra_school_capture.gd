extends SceneTree
## Actual Solo scene, scripted relocation to the school (not a full route drive).
## Captures from the visitor's own first-person camera; no test scenery.
var g:Node
var s:CanvasLayer
var view:SubViewport
var body:CharacterBody3D
var pad:Node3D
var school:Node3D
var hit_count:=0
var kit_count:=0
var kit_clear:=true
var req:=2

func _initialize()->void:run.call_deferred()
func frames(n:int)->void:
	for _i in n: await process_frame
func run()->void:
	var output:=OS.get_environment("OROM_CAPTURE")
	if output.is_empty() or not DirAccess.dir_exists_absolute(output):quit(2);return
	var profile:=OS.get_environment("OROM_COMPARE_PROFILE")
	if profile not in ["high","ultra"]:quit(2);return
	req=3 if profile=="ultra" else 2
	RenderingServer.set_render_loop_enabled(false)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(6)
	g=current_scene
	g.find_child("SettingsButton",true,false).pressed.emit();await frames(2)
	for _i in 4:
		if g.quality==req:break
		g.find_child("QualityButton",true,false).pressed.emit();await frames(2)
	if g.quality!=req:quit(2);return
	g.find_child("MenuBack",true,false).pressed.emit();await frames(2)
	g.find_child("SoloButton",true,false).pressed.emit()
	for _i in 1600:
		await physics_frame
		if is_instance_valid(g.session) and not g._loading and g.session.active() and g.session.fleet.parking_ready:break
	if g._loading or not is_instance_valid(g.session):quit(3);return
	s=g.session;view=s.viewport;body=s.visitor;pad=s.world.panj
	s._set_clean_view(true)
	if not body.first_person:body.toggle_camera()
	var centre:Vector3=pad.to_global(Vector3(-15.,.15,-42.))
	body.global_position=centre;body.last_safe_position=centre;body.velocity=Vector3.ZERO
	s.world.set_visit_focus(centre)
	for _i in 300:
		await physics_frame
		if pad.built:break
	if not pad.built or pad.art.size()!=6:quit(4);return
	school=pad.art.school
	var kit:=school.get_node_or_null("PanjSchoolVineTrellis") as MeshInstance3D
	if is_instance_valid(kit):
		kit_count=1
		var aabb:=kit.mesh.get_aabb()
		var arr:=kit.mesh.surface_get_arrays(0)
		var vertices:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
		for v in vertices:
			if absf(v.x)<1.89 or (v.y<2.03 and (absf(v.x)<6.47 or v.z>4.13)):kit_clear=false
		print("PANJ_TRELLIS bounds=",aabb," verts=",vertices.size()," triangles=",arr[Mesh.ARRAY_INDEX].size()/3," surfaces=",kit.mesh.get_surface_count()," lod_end=",kit.visibility_range_end," shadows=",kit.cast_shadow," collision_children=",kit.find_children("*","CollisionObject3D",true,false).size()," keep_clear=",kit_clear)
	var expect_kit:=int(OS.get_environment("OROM_EXPECT_KIT"))
	if kit_count!=expect_kit or not kit_clear:quit(9);return
	for coords:Array in [
		["street",Vector3(1.1,.1,16.4),Vector3(0.,1.,1.8)],
		["walk",Vector3(.6,.1,12.1),Vector3(-.3,.12,8.4)],
		["trellis",Vector3(-3.25,.1,9.60),Vector3(-4.65,2.32,4.18)],
	]:
		var p:Vector3=school.to_global(coords[1])
		var t:Vector3=school.to_global(coords[2])
		body.global_position=p;body.last_safe_position=p;body.velocity=Vector3.ZERO
		s.world.set_visit_focus(p)
		var d:Vector3=t-(p+Vector3.UP*1.55)
		body.yaw=atan2(-d.x,-d.z);body.pitch=atan2(d.y,Vector2(d.x,d.z).length())
		for _i in 100:await physics_frame
		if not body.is_on_floor():printerr("Not grounded");quit(5);return
		for _i in 5:
			view.render_target_update_mode=SubViewport.UPDATE_ONCE
			await process_frame
			RenderingServer.force_draw(false)
			await process_frame
		var img:=view.get_texture().get_image()
		if img.save_png(output.path_join(str(coords[0])+".png"))!=OK:quit(6);return
		print("PANJ_SCHOOL_FRAME ",coords[0]," eye=",view.get_camera_3d().global_transform," size=",img.get_size()," draws=",view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)," primitives=",view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
	var world:=body.get_world_3d().direct_space_state
	for i in 21:
		for x:float in [-.78,0.,.78]:
			var at:Vector3=school.to_global(Vector3(x,0.,lerpf(6.32,16.95,i/20.)))
			var q:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*.48,at-Vector3.UP*.3,1,[body.get_rid()])
			var h:=world.intersect_ray(q)
			if not h.is_empty() and absf(h.position.y-at.y)<.05:hit_count+=1
	print("PANJ_SCHOOL_FLOOR ",hit_count,"/63; sites=",pad.art.size())
	g.queue_free()
	await frames(3)
	quit(0 if hit_count==63 else 7)
