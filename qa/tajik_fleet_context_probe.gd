extends SceneTree
## Visual-only road/parking probe. Nothing is registered as a driveable car,
## resident, new terrain feature or saved vehicle. Manual reference test.
const Game = preload("res://game/main.tscn")
const Layout = preload("res://game/rural_layout.gd")
const CENTRE := Vector3(310.75,92.0,1490.45)
var game:Node3D
var optic:Camera3D
var view_results:Array[Dictionary]=[]
var native:=false

func _initialize() -> void: execute.call_deferred()

func one_frame(key:String, eye:Vector3,target:Vector3,fov:float,path:String) -> void:
	optic.global_position=eye
	optic.look_at(target,Vector3.UP)
	optic.fov=fov
	RenderingServer.force_sync()
	await process_frame
	RenderingServer.viewport_set_update_mode(root.get_viewport_rid(),RenderingServer.VIEWPORT_UPDATE_ALWAYS)
	RenderingServer.force_draw(false)
	var frame:=root.get_texture().get_image()
	var saved:=frame!=null and not frame.is_empty() and frame.save_png(path.path_join(key+".png"))==OK
	view_results.append({"frame":key,"rendered":saved,"eye":eye,"target":target,"fov":fov})
	RenderingServer.viewport_set_update_mode(root.get_viewport_rid(),RenderingServer.VIEWPORT_UPDATE_DISABLED)

func execute() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=5 or not args[0].begins_with("res://qa/fixtures/fleet_context/"):
		printerr("Use: fixture.glb or prepared parked.tscn output expected_length_m expected_width_m expected_height_m")
		quit(2)
		return
	var path:=ProjectSettings.globalize_path(args[1])
	if DirAccess.make_dir_recursive_absolute(path)!=OK:
		quit(2);return
	var expected:=Vector3(float(args[3]),float(args[4]),float(args[2]))
	if expected.x<1.45 or expected.x>2.2 or expected.y<1.1 or expected.y>1.95 or expected.z<3.4 or expected.z>5.35:
		printerr("Refuse implausible fixture dimensions")
		quit(2);return
	var model_parts:Dictionary={}
	var asset_sha:=FileAccess.get_sha256(args[0])
	var asset_bytes:=FileAccess.get_file_as_bytes(args[0]).size()
	if args[0].ends_with("/parked.tscn"):
		var folder:String=args[0].get_base_dir()
		var receipt:Variant=JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("source-receipt.json")))
		if not receipt is Dictionary or receipt.get("fixture_sha256","")!=asset_sha or not receipt.get("parts", null) is Dictionary:
			printerr("Wrapper source receipt missing or mismatched")
			quit(2);return
		asset_bytes=0
		for role in ["body_near","interior_near","wheel_near"]:
			var ext:=".glb" if FileAccess.file_exists(folder.path_join(role+".glb")) else ".gltf"
			var path_role:=folder.path_join(role+ext)
			var info:Dictionary=receipt.parts.get(role,{})
			var bytes:=FileAccess.get_file_as_bytes(path_role).size()
			if bytes<=0 or info.get("bytes",-1)!=bytes or info.get("sha256","")!=FileAccess.get_sha256(path_role):
				printerr("Mismatched scene role: ",role)
				quit(2);return
			asset_bytes+=bytes
			model_parts[role]=info
	elif not args[0].ends_with(".glb") or asset_bytes<=0:
		printerr("Expected one exact GLB or a prepared parking wrapper")
		quit(2);return
	var asset:=load(args[0]) as PackedScene
	if asset==null:
		printerr("Fixture did not import")
		quit(2);return
	root.size=Vector2i(960,540)
	native=DisplayServer.get_name()!="headless"
	RenderingServer.viewport_set_update_mode(root.get_viewport_rid(),RenderingServer.VIEWPORT_UPDATE_DISABLED)
	game=Game.instantiate()
	game.inspection=true
	root.add_child(game)
	game.settings.adaptive=false
	game.settings.quality=clampi(OS.get_environment("FLEET_STOCK_QUALITY").to_int(),0,2)
	game._apply_settings()
	game.frame_sampling_active=false
	game.controls.hud_visible=false
	game.player.enabled=false
	game.player.set_physics_process(false)
	game.player.global_position=CENTRE+Vector3(3.2,.065,-3.9)
	game.player.reset_motion()
	game._update_rural_observers()
	game.climate.elapsed_seconds=(10.4-game.Climate.START_HOUR)*60.0
	game._update_climate(0.0)
	var ready:=false
	var until:=Time.get_ticks_msec()+145000
	while Time.get_ticks_msec()<until:
		var d:Dictionary=game.world_stream.diagnostics()
		if game.initialized and game.world_stream.is_area_ready(CENTRE,37.0) and bool(d.backdrop_ready) and is_instance_valid(game.rural_world.town):
			ready=true;break
		await process_frame
	if not ready:
		printerr("The actual Chashmasor parking site never streamed")
		quit(3);return
	var car:=asset.instantiate() as Node3D
	game.add_child(car)
	car.global_position=CENTRE
	var bounds:=AABB()
	var found:=false
	var primitives:=0
	var surfaces:=0
	for child in car.find_children("*","MeshInstance3D",true,false):
		var model:=child as MeshInstance3D
		if model.mesh==null or not model.visible:continue
		var arr:=model.mesh as ArrayMesh
		if arr==null:continue
		var box: AABB = (car.global_transform.affine_inverse()*model.global_transform)*arr.get_aabb()
		bounds=bounds.merge(box) if found else box
		found=true
		for i in arr.get_surface_count():
			surfaces+=1
			var count:int=arr.surface_get_array_index_len(i)
			primitives+=(arr.surface_get_array_len(i) if count==0 else count)/3
	if not found:
		quit(3);return
	# Factory envelope tolerances allow mirrors, rack and antenna, not scaling.
	# No transform is applied to make an incorrect vehicle fit.
	var dims_ok:=absf(bounds.size.z-expected.z)<.20 and bounds.size.x>=expected.x-.08 and bounds.size.x<=expected.x+.36 and absf(bounds.size.y-expected.y)<.43
	var shape:=BoxShape3D.new()
	shape.size=Vector3(expected.x-.10,expected.y-.17,expected.z-.12)
	var check:=PhysicsShapeQueryParameters3D.new()
	check.shape=shape
	check.collision_mask=1
	check.transform=Transform3D(Basis.IDENTITY,CENTRE+Vector3.UP*(expected.y*.5+.13))
	var obstacles:=game.get_world_3d().direct_space_state.intersect_shape(check,8)
	var ground: Array=[]
	for x in [-1.0,1.0]:
		for z in [-1.0,1.0]:
			var p:=CENTRE+Vector3(x*expected.x*.4,0,z*expected.z*.36)
			ground.append(float(game.rural_world.ground_height(p.x,p.z)))
	var high:float=ground.max()
	var low:float=ground.min()
	var fit:=obstacles.is_empty() and high-low<=.12 and absf(low-CENTRE.y)<=.12
	if native:
		optic=Camera3D.new()
		optic.near=.04
		optic.far=55.0
		game.add_child(optic)
		optic.make_current()
		game.process_mode=Node.PROCESS_MODE_DISABLED
		await one_frame("village-front-quarter",CENTRE+Vector3(-4.8,2.18,-5.0),CENTRE+Vector3(0,.82,0),44.0,path)
		await one_frame("village-side",CENTRE+Vector3(5.9,1.82,-.95),CENTRE+Vector3(0,.75,0),42.0,path)
		await one_frame("village-rear-quarter",CENTRE+Vector3(-3.8,1.95,4.0),CENTRE+Vector3(0,.78,0),47.0,path)
	var result:={"scene":"Main.tscn","placement":"temporary stationary visual-only Chashmasor inspection",
		"map_changed":false,"quality":game.settings.quality,"renderer":RenderingServer.get_current_rendering_method(),
		"fixture_sha256":asset_sha,"model_bytes":asset_bytes,"model_parts":model_parts,
		"centre":CENTRE,"bounds":bounds,"expected":expected,"dimension_fit":dims_ok,"parking_fit":fit,
		"collision_overlap_count":obstacles.size(),"ground":ground,"surfaces":surfaces,"mesh_triangles":primitives,
		"views":view_results,"physics_unchanged":true,"production_npc_or_car_replace":false,"physical_phone_benchmark":false}
	var receipt:=FileAccess.open(path.path_join("fleet-context.json"),FileAccess.WRITE)
	if receipt==null:quit(4);return
	receipt.store_string(JSON.stringify(result,"  "))
	receipt.close()
	print("TAJIK_FLEET_CONTEXT ",JSON.stringify(result))
	var passed:=dims_ok and fit and (not native or view_results.size()==3 and view_results.all(func(row):return row.rendered))
	game.queue_free()
	await process_frame
	quit(0 if passed else 1)
