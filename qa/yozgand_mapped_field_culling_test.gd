extends SceneTree
## Real authored corridor plots and original DEM sampling. A bounded native
## raster uses the old single-mesh builder and the candidate in the same world
## and two real Camera3D/SubViewport pairs. Not whole-world rendering or FPS.
const Streets = preload("res://assets/yozgand_real/streets.gd")
const Context = preload("res://game/yozgand/corridor_context.gd")
const Corridor = preload("res://game/yozgand/route_corridor.gd")
const CorrData = preload("res://game/yozgand/route.json")
const Dem = preload("res://game/yozgand/corridor-dem.json")
const Data = preload("res://game/yozgand/corridor-context.json")
var checks := 0
var failures := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok: failures+=1
	print("FIELD_CULL_" + ("PASS" if ok else "FAIL") + " " + label)

func run() -> void:
	RenderingServer.set_render_loop_enabled(false)
	var vp:=SubViewport.new();vp.size=Vector2i(480,270);vp.own_world_3d=true;root.add_child(vp)
	var c:=Corridor.new();vp.add_child(c)
	check(c.setup(CorrData.data,Callable(),[],Dem.data),"real route parameters and unmodified DEM")
	var parcels: Array = []
	for row in Data.data.polygon_features:
		if row.kind=="farmland" and not row.rings.is_empty():
			parcels.append({"id":row.id,"kind":row.kind,"polygon":row.rings[0]})
	var ctx:=Context.new();vp.add_child(ctx);ctx.route=c
	var before:=Streets.new(); vp.add_child(before)
	var start:=Time.get_ticks_usec()
	var report: Dictionary = before.build([],parcels,ctx._ground_y)
	var baseline_build_us := Time.get_ticks_usec()-start
	start=Time.get_ticks_usec()
	ctx._build_mapped_fields(parcels)
	var split_build_us := Time.get_ticks_usec()-start
	var base: MeshInstance3D = before.get_node("RoadFieldSurface")
	var shards: Array[MeshInstance3D] = []
	var future: Array = []
	for batch: Node in ctx._ground_layer.get_children():
		var surface := batch.get_node_or_null("RoadFieldSurface") as MeshInstance3D
		if surface!=null: shards.append(surface)
	check(parcels.size()==7 and shards.size()==2,"seven authored pieces kept in two disjoint packs")
	if shards.size()!=2: quit(2);return
	future.append(parcels[0])
	var overlap: Dictionary = parcels[0].duplicate(true);overlap.id="qa:overlap:0";future.append(overlap)
	check(ctx._field_groups(future).size()==1,"future overlapping bounds retain ordered stock single draw")
	var material := base.get_active_material(0) as ShaderMaterial
	var shared := shards[0].get_active_material(0) as ShaderMaterial
	var same_uniforms:=true
	for u: Dictionary in material.shader.get_shader_uniform_list():
		if material.get_shader_parameter(u.name) != shared.get_shader_parameter(u.name):same_uniforms=false
	check(material.shader==shared.shader and shared==shards[1].get_active_material(0) and same_uniforms,
		"identical installed shader and textures, one actual candidate material resource")
	var mesh_arrays:Array=base.mesh.surface_get_arrays(0)
	for key:int in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2,Mesh.ARRAY_INDEX]:
		var cursor:=0
		var vertex_base:=0
		var equal:=true
		for mesh: MeshInstance3D in shards:
			var data:Array = mesh.mesh.surface_get_arrays(0)
			for q in data[key]:
				var prior: Variant = mesh_arrays[key][cursor] if cursor<mesh_arrays[key].size() else null
				if (q+vertex_base if key==Mesh.ARRAY_INDEX else q) != prior: equal=false
				cursor+=1
			vertex_base+=data[Mesh.ARRAY_VERTEX].size()
		check(equal and cursor==mesh_arrays[key].size(),"exact source ordered array "+str(key))
	check(base.global_transform.is_equal_approx(Transform3D.IDENTITY)
		and shards[0].global_transform==base.global_transform and shards[1].global_transform==base.global_transform,
		"same local shader coordinates and world geometry transform")
	check(shards.all(func(mesh:MeshInstance3D)->bool:return mesh.cast_shadow==base.cast_shadow)
		and base.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		and ctx._ground_layer.find_children("*","CollisionObject3D",true,false).is_empty(),
		"existing shadow-off policy and no collision objects")
	check(not ctx.is_processing() and not ctx.is_physics_processing(),"no per-frame camera script, global hides or world polling")
	print("FIELD_CULL_STOCK_ARRAYS vertices=",report.vertices," triangles=",report.triangles,
		" before_build_diagnostic_us=",baseline_build_us," split_build_diagnostic_us=",split_build_us)
	if DisplayServer.get_name()!="headless":
		await render_pair(vp,c,before,ctx._ground_layer,shards)
	quit(failures)
	print("FIELD_CULL_RESULT ", checks-failures,"/",checks," renderer=",RenderingServer.get_current_rendering_method())

func render_pair(vp: SubViewport,c: Node3D,before: Node3D,after: Node3D,mesh: Array[MeshInstance3D]) -> void:
	var secondary:=SubViewport.new();secondary.size=vp.size;secondary.world_3d=vp.find_world_3d();root.add_child(secondary)
	check(secondary.find_world_3d()==vp.find_world_3d(), "real secondary viewport sees the same native World3D")
	var primary_cam:=Camera3D.new(); vp.add_child(primary_cam); primary_cam.make_current()
	var secondary_cam:=Camera3D.new();secondary.add_child(secondary_cam);secondary_cam.make_current()
	var environment := Environment.new()
	environment.background_mode=Environment.BG_COLOR
	environment.background_color=Color(.10,.17,.22)
	environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color=Color(.9,.89,.81)
	environment.ambient_light_energy=.8
	var light:=DirectionalLight3D.new();light.rotation_degrees=Vector3(-54.,115.,0.);vp.add_child(light)
	var a:=mesh[0].get_aabb().get_center()
	var b:=mesh[1].get_aabb().get_center()
	var mid:Vector3=(a+b)*.5
	var at:Vector3=c.nearest(Vector2(mid.x,mid.z))
	var native:Vector3=c.point_at(at.x)
	for i in 2:
		var cam:=primary_cam if i==0 else secondary_cam
		cam.environment=environment;cam.fov=60.;cam.far=4800.
		cam.global_position=native+Vector3.UP*1.65
		cam.look_at(a if i==0 else b)
	print("FIELD_CULL_LENSES route_station=",at.x," eye=",primary_cam.global_position,
		" targets=",a," ",b)
	var images:Array[Image]=[]
	var counts:Array[Vector2i]=[]
	var shadows:Array[int]=[]
	for state in 2:
		before.visible=state==0;after.visible=state==1
		for view:SubViewport in [vp,secondary]:
			for _i in 2:
				await process_frame
				view.render_target_update_mode=SubViewport.UPDATE_ONCE
				RenderingServer.force_draw(false)
				await process_frame
			images.append(view.get_texture().get_image())
			counts.append(Vector2i(view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
				view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)))
			shadows.append(view.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
	for i in 2:
		var old:Image=images[i];var next:Image=images[i+2]
		var variable:=false
		var first:=old.get_pixel(0,0)
		for y in range(2,old.get_height(),3):
			for x in range(2,old.get_width(),3):
				if not old.get_pixel(x,y).is_equal_approx(first):variable=true
		check(variable and old.get_data()==next.get_data(),"same visible field pixels in native viewpoint "+str(i))
		check(counts[i+2].x==counts[i].x and counts[i+2].y>0 and counts[i+2].y<=float(counts[i].y)*.75
			and shadows[i+2]==shadows[i], "fewer submitted triangles, no additional draw or shadow in viewpoint "+str(i))
		var folder:=OS.get_environment("OROM_CAPTURE")
		if not folder.is_empty():
			old.save_png(folder.path_join("field%d-before.png"%i));next.save_png(folder.path_join("field%d-after.png"%i))
	print("FIELD_CULL_NATIVE_COUNTS ",counts," shadows=",shadows, " device=",RenderingServer.get_video_adapter_name())
