extends SceneTree
const AREA=preload("res://game/yozgand/yozgand_real.tscn")
const PREVIEW=preload("res://game/yozgand/visit_lighting.gd")
const PLAYER=preload("res://game/player.gd")
const SITES=preload("res://game/yozgand/civic.json")
var view:SubViewport
var area:Node3D
var mosque:Node3D
var spill:Node3D

class Observer extends Node3D:
	var camera:=Camera3D.new()
	func _ready()->void:add_child(camera)

class Stick extends Control:
	var axis:=Vector2.ZERO
	func movement()->Vector2:return axis
	func running()->bool:return true
	func travel_speed(_walk:float,run:float)->float:return axis.length()*run
	func consume_look()->Vector2:return Vector2.ZERO
	func reset_input()->void:axis=Vector2.ZERO

func _initialize()->void:call_deferred("run")
func tick(n:int)->void:
	for _i in n:await physics_frame

func run()->void:
	view=SubViewport.new();view.own_world_3d=true;view.size=Vector2i(1008,630);view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(view);area=AREA.instantiate();view.add_child(area)
	await tick(6)
	mosque=area.get_node_or_null("CivicDestinations/mosque")
	if not area.build_ok or mosque==null:
		printerr("Mosque did not mount in actual village runtime");quit(1);return
	spill=mosque.get_node("ExistingAyvonLightSpill")
	if not is_instance_valid(spill.surface):
		printerr("Existing mosque practical or threshold not available");quit(1);return
	var folder:=OS.get_environment("OROM_CAPTURE")
	if folder.is_empty():await proof()
	else:await pictures(folder)

func point(p:Vector3)->Vector3:return mosque.to_global(p)

func proof()->void:
	var errors:=PackedStringArray()
	var src:=mosque.get_node("HallPracticalB") as OmniLight3D
	var rays:=0
	var spaces:=area.get_world_3d().direct_space_state
	var cap:=CapsuleShape3D.new();cap.radius=.28;cap.height=1.70
	var site:Dictionary=SITES.data.filter(func(s:Dictionary)->bool:return s.id=="mosque")[0]
	var gate:Vector3=mosque.get_node("ParcelGate").global_position
	var begin:=Vector3(site.join[0],area.height_local(site.join[0],site.join[1]),site.join[1])
	area.set_visit_focus(begin);await tick(3)
	var actual_lights:int=mosque.find_children("*","Light3D",true,false).size()
	if actual_lights!=3 or spill.get_child_count()!=1 or spill.surface.get_child_count()!=0 or not is_equal_approx(src.light_energy,.79):
		errors.append("Existing authored lights/collision changed")
	for dx:float in [-33.7,-33.05,-32.5,-32.,-31.,-29.2,-28.1,-26.,-22.,-17.,-14.6]:
		for z:float in [63.52,64.,64.48]:
			var p:=point(Vector3(dx,0.,z))
			var q:=PhysicsRayQueryParameters3D.create(p+Vector3.UP*.38,p-Vector3.UP*.34,1)
			var hit:=spaces.intersect_ray(q);rays+=1
			if hit.is_empty():
				errors.append("Ayvon floor unsupported at "+str([dx,z]));continue
			var query:=PhysicsShapeQueryParameters3D.new();query.shape=cap;query.transform.origin=hit.position+Vector3.UP*.91
			if not spaces.intersect_shape(query,1).is_empty():errors.append("Walk obstructed at "+str([dx,z]))
	# The painted floor highlight must follow this exact practical, not the
	# torch or another light. Restore the authored light before walking.
	var authored_energy:=src.light_energy
	src.hide()
	if spill.surface.visible or spill.is_processing():
		errors.append("Hidden hall practical leaves independent spill")
	src.show()
	if not spill.surface.visible or not spill.is_processing():
		errors.append("Returning hall practical does not restore the spill")
	src.light_energy=0.0
	for _i in 2:await process_frame
	if spill.surface.visible:
		errors.append("Zero-energy hall practical leaves independent spill")
	src.light_energy=authored_energy
	for _i in 2:await process_frame
	if not spill.surface.visible:
		errors.append("Restoring hall energy does not restore the spill")
	var player:=PLAYER.new();var stick:=Stick.new();view.add_child(stick)
	player.position=begin+Vector3.UP*.13;player.last_safe_position=player.position
	player.playable_position=Callable(area,"valid_visit_position");player.playable_floor=Callable(area,"visit_floor_at")
	player.water_height=func(_x:float,_z:float)->float:return -INF
	player.controls=stick;view.add_child(player);await tick(16)
	var reached:=0;var air:=0;var walls:=0;var ticks:=0
	for goal:Vector3 in [gate,point(Vector3(-23.2,0.,64.)),point(Vector3(-29.6,0.,64.)),point(Vector3(-33.9,0.,64.))]:
		for _i in 460:
			var d:=goal-player.global_position;d.y=0.
			if d.length()<.29:
				reached+=1;break
			d=d.normalized();player.yaw=atan2(-d.x,-d.z);stick.axis=Vector2(0.,-1.)
			await physics_frame;ticks+=1
			if not player.is_on_floor():air+=1
			if player.is_on_wall():walls+=1
	if reached!=4 or air>2 or walls>0:
		errors.append("Original street-to-hall physical passage not proven")
	var tris:int=spill.surface.mesh.surface_get_array_index_len(0)/3
	var report:Dictionary={"ok":errors.is_empty(),"engine":Engine.get_version_info().string,"settlement_scene":"existing_yozgand","proof_samples":rays,
		"stock_passage":{"reached":reached,"ticks":ticks,"walls":walls,"air":air},"new_geometry_triangles":tris,"new_textures":0,
		"existing_site_light_count":actual_lights,"added_light_count":0,"existing_hall_light_energy":src.light_energy,"errors":errors}
	var out:=FileAccess.open("user://ayvon-threshold-native.json",FileAccess.WRITE)
	if out!=null:out.store_string(JSON.stringify(report,"  ")+"\n")
	print("YOZGAND_AYVON_PROOF ",JSON.stringify(report));quit(0 if errors.is_empty() else 1)

func pictures(folder:String)->void:
	var env:=WorldEnvironment.new();var e:=Environment.new();var sky:=Sky.new();var sm:=ProceduralSkyMaterial.new()
	sky.sky_material=sm;e.sky=sky;e.background_mode=Environment.BG_SKY;env.environment=e;view.add_child(env)
	var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-42.,-29.,0.);sun.light_energy=.73;view.add_child(sun)
	var person:=Observer.new();view.add_child(person)
	var cam:=person.camera;cam.fov=61.;cam.current=true;cam.far=1000.
	var ui:=Control.new();root.add_child(ui)
	var light:=PREVIEW.new();ui.add_child(light)
	if not light.setup(view,ui,person):
		printerr("Existing visit lighting unavailable");quit(1);return
	light.set_mode(2)
	cam.position=point(Vector3(-23.7,1.65,63.80))
	cam.look_at(point(Vector3(-33.35,1.06,64.12)))
	area.set_visit_focus(cam.position)
	for name:String in ["before_off","after_off","before_torch","after_torch"]:
		spill.visible=name.begins_with("after")
		light.torch.visible=name.ends_with("torch")
		for _i in 2:
			await process_frame
			await RenderingServer.frame_post_draw
		var err:=view.get_texture().get_image().save_png(folder.path_join(name+".png"))
		if err!=OK:printerr("Capture error ",err);quit(1);return
		print("YOZGAND_AYVON_CAPTURE ",name," draws=",view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)," primitives=",view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
	quit()
