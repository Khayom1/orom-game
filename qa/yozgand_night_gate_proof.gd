extends SceneTree
const AREA=preload("res://game/yozgand/yozgand_real.tscn")
const NATIVE_LIGHT=preload("res://game/yozgand/visit_lighting.gd")
const SITES=preload("res://world/yozgand/family_sites.json")
var view:SubViewport
var area:Node3D
var cue:Node3D
var errs:=PackedStringArray()

class ViewActor extends Node3D:
	var camera:=Camera3D.new()
	func _ready()->void:add_child(camera)

func _initialize()->void:call_deferred("run")
func _tick(n:int)->void:
	for _i in n:await physics_frame
func run()->void:
	view=SubViewport.new();view.own_world_3d=true;view.size=Vector2i(1008,630)
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	area=AREA.instantiate();view.add_child(area)
	var spawn:Vector3=area.arrival_marker()
	area.set_visit_focus(spawn)
	await _tick(6)
	cue=area.get_node("AuthoredGateNightCues")
	if not area.build_ok or not is_instance_valid(cue.mesh_node) or cue.placements.size()!=2:
		printerr("Night cue mounting failed");quit(1);return
	var folder:=OS.get_environment("OROM_CAPTURE")
	if folder.is_empty():await physics_gate()
	else:await pictures(folder)

func physics_gate()->void:
	var space:=area.get_world_3d().direct_space_state
	var n:=0
	var stats:Array[Dictionary]=[]
	var pool=cue.mesh_node.mesh.surface_get_arrays(0)
	var tris:int=pool[Mesh.ARRAY_INDEX].size()/3
	if cue.get_child_count()!=1 or cue.mesh_node.get_child_count()!=0:
		errs.append("Cue contains a scene object other than its single visual mesh")
	for p:Dictionary in cue.placements:
		var p1:Vector3=p.wall_face;var p2:Vector3=p.visible_face
		area.set_visit_focus(p1);await _tick(4)
		var sources:Array[float]=[]
		for pair:Array in [[p1,p.front],[p2,p.approach_face]]:
			var face:Vector3=pair[0];var front:Vector3=pair[1]
			var q:=PhysicsRayQueryParameters3D.create(face+front*.15,face-front*.18,1)
			var hit:=space.intersect_ray(q);n+=1
			if hit.is_empty() or (face-(hit.position as Vector3)).length()>.065:
				errs.append("No physical pier backing for "+str(p.home))
			else:sources.append(snappedf((face-(hit.position as Vector3)).length(),.001))
		var row:Dictionary=SITES.data.placements.filter(func(x:Dictionary)->bool:return int(x.address)==p.home)[0]
		var g:=Vector2(row.gate_xz[0],row.gate_xz[1]);var j:=Vector2(row.road_join_xz[0],row.road_join_xz[1])
		var caps:=CapsuleShape3D.new();caps.radius=.27;caps.height=1.72
		for u:float in [.1,.35,.60,.85,.96]:
			var xz:=j.lerp(g,u)
			var y:float=area.height_local(xz.x,xz.y)
			var q:=PhysicsRayQueryParameters3D.create(Vector3(xz.x,y+.46,xz.y),Vector3(xz.x,y-.33,xz.y),1)
			var hit:=space.intersect_ray(q);n+=1
			if hit.is_empty():errs.append("No gate path support "+str(p.home));continue
			var cap:=PhysicsShapeQueryParameters3D.new();cap.shape=caps
			cap.transform.origin=hit.position+Vector3.UP*.91
			if not space.intersect_shape(cap,1).is_empty():errs.append("Blocked gate path "+str(p.home))
		stats.append({"address":p.home,"plate_to_pier_gaps_m":sources,"approach_center_m":j.distance_to(g)})
	var report:Dictionary={"ok":errs.is_empty(),"engine":Engine.get_version_info().string,"independent_ground_or_mount_checks":n,
		"meshes":1,"triangles":tris,"textures_new":0,"new_lights":0,"new_collision_shapes":0,"sites":stats,"errors":errs}
	var f:=FileAccess.open("user://gate-night-proof.json",FileAccess.WRITE)
	if f!=null:f.store_string(JSON.stringify(report,"  ")+"\n")
	print("YOZGAND_GATE_NIGHT ",JSON.stringify(report));quit(0 if errs.is_empty() else 1)

func pictures(folder:String)->void:
	# Same native private-visit light controller, no changes to its night or torch setup.
	var env:=WorldEnvironment.new();var e:=Environment.new();var sky:=Sky.new();var sm:=ProceduralSkyMaterial.new()
	sky.sky_material=sm;e.sky=sky;e.background_mode=Environment.BG_SKY;env.environment=e;view.add_child(env)
	var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-42.,-29.,0.);sun.light_energy=.73;view.add_child(sun)
	var avatar:=ViewActor.new();view.add_child(avatar)
	var cam:=avatar.camera;cam.fov=64.;cam.current=true;cam.far=2200.
	var ui:=Control.new();root.add_child(ui)
	var light:=NATIVE_LIGHT.new();ui.add_child(light)
	if not light.setup(view,ui,avatar):
		printerr("Native night controls not available");quit(1);return
	light.set_mode(2)
	var gate:Dictionary=cue.placements[0]
	var k:Vector3=gate.visible_face;var edge:Vector3=gate.approach_face;var out:Vector3=gate.front
	# Same near-eye position for comparisons. Keep physically on village verge,
	# looking along the lane toward the native H32 porch-side enamel marker.
	var near:=k+edge*5.2+out*1.72-Vector3.UP*.12
	cam.position=near
	cam.look_at(k+Vector3.UP*.12)
	for key:String in ["before_off","after_off","before_torch","after_torch"]:
		cue.visible=key.begins_with("after")
		light.torch.visible=key.ends_with("torch")
		for _i in 2:
			await process_frame
			await RenderingServer.frame_post_draw
		var err:=view.get_texture().get_image().save_png(folder.path_join(key+".png"))
		if err!=OK:printerr("Capture failed ",err);quit(1);return
		print("YOZGAND_NIGHT_GATE_CAPTURE ",key," draws=",view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)," primitives=",view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
	quit()
