extends SceneTree
## TERRAIN-01: real keyboard walking in both directions over the legacy/rural
## seam and all of the shore bridge. Exact production player and colliders.
## One disclosed initial placement; thereafter shipped keyboard input and physics.
const Scene=preload("res://game/main.tscn")
const Layout=preload("res://game/rural_layout.gd")
var game:Node3D
var checks:Array[Dictionary]=[]
var began:=0

func _initialize() -> void:_run.call_deferred()

func check(label:String,ok:bool,detail:Variant="") -> void:
	checks.append({"test":label,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))

func frames(count:int) -> void:
	for i in count:await physics_frame

func key(code:Key,pressed:bool) -> void:
	var event:=InputEventKey.new();event.physical_keycode=code;event.pressed=pressed
	Input.parse_input_event(event);Input.flush_buffered_events()

func _run() -> void:
	began=Time.get_ticks_msec();root.size=Vector2i(1280,720)
	game=Scene.instantiate();game.inspection=true;root.add_child(game)
	game.frame_sampling_active=false;Engine.max_fps=0
	game.player.enabled=false;game.player.set_physics_process(false)
	game.player.position=Vector3(0,Layout.walk_height(0,206)+.025,206)
	game.player.reset_motion();game._update_rural_observers()
	var deadline:=Time.get_ticks_msec()+20000
	while not game.world_stream.is_area_ready(Vector3(0,7.2,218),8) and Time.get_ticks_msec()<deadline:await process_frame
	check("actual main scene prepares the first rural collider",game.world_stream.is_area_ready(Vector3(0,7.2,218),8))
	game.player.enabled=true;game.player.set_physics_process(true);await frames(12)
	var targets:Array[Vector3]=[Vector3(0,0,216),Vector3(0,0,260),Vector3(-45.0*50.0/85.0,0,310),Vector3(-45,0,345),Vector3(-45.0*50.0/85.0,0,310),Vector3(0,0,260),Vector3(0,0,216),Vector3(0,0,206)]
	var seam_out:=0;var seam_back:=0;var seam_unsupported:=0
	var target:=0;var travelled:=0.0;var maximum_step:=0.0;var maximum_error:=0.0;var minimum_contact:=INF
	var bridge_frames:=0;var bridge_supported:=0;var water_on_bridge:=false;var largest:Dictionary={}
	var overlap_contacts:Dictionary={};var failed_contacts:Array[Dictionary]=[]
	var last:Vector3=game.player.position
	key(KEY_W,true)
	for tick in 9000:
		var offset:Vector3=targets[target]-game.player.position;offset.y=0
		if offset.length()<.16:
			if target==targets.size()-1:break
			target+=1;offset=targets[target]-game.player.position;offset.y=0
		game.player.yaw=atan2(-offset.x,-offset.z)
		await physics_frame
		var at:Vector3=game.player.position
		var step:=at.distance_to(last);travelled+=Vector2(at.x-last.x,at.z-last.z).length();maximum_step=maxf(maximum_step,step);last=at
		if at.z>208 and at.z<224:
			if target<4:seam_out+=1
			else:seam_back+=1
			if not game.player.is_on_floor():seam_unsupported+=1
		var expected:=Layout.walk_height(at.x,at.z)
		var error:=absf(at.y-expected)
		if error>maximum_error:
			maximum_error=error;largest={"position":at,"expected":expected,"terrain":Layout.height(at.x,at.z),"floor":game.player.is_on_floor(),"velocity":game.player.velocity}
		var bridge:=Layout.bridge_deck(at.x,at.z)
		if is_finite(bridge) and at.z>297 and at.z<327:
			water_on_bridge=water_on_bridge or game.player.in_water or game.player.swimming
			var hit:=game.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*.3,at-Vector3.UP*.5,1))
			var label:=str(hit.collider.name) if not hit.is_empty() else "missing"
			if bridge-Layout.height(at.x,at.z)>.20:
				# At dry approaches the road and deck deliberately overlap. Across
				# the actual cut channel, only the real bridge may support feet.
				bridge_frames+=1
				if game.player.is_on_floor() and label=="BridgeDeckAndRails":
					bridge_supported+=1;minimum_contact=minf(minimum_contact,at.y-hit.position.y)
				elif failed_contacts.size()<8:failed_contacts.append({"position":at,"floor":game.player.is_on_floor(),"collider":label,"terrain":Layout.height(at.x,at.z),"deck":bridge})
			else:overlap_contacts[label]=int(overlap_contacts.get(label,0))+1
	key(KEY_W,false);await frames(10)
	check("actual Player returns over the retained route and shore bridge",target==7 and game.player.position.z<206.3 and travelled>290,{"travelled_m":travelled,"final":game.player.position})
	check("real player feet match terrain or physical deck within the retained 20cm bound",maximum_error<.20,{"maximum_error_m":maximum_error,"largest":largest})
	check("continuous movement has no position resets or jumps",maximum_step<.25,{"maximum_step_m":maximum_step})
	check("bridge contact is physically supported above the stream without swimming",bridge_frames>100 and bridge_supported==bridge_frames and not water_on_bridge,{"observations":bridge_frames,"supported":bridge_supported,"minimum_foot_to_deck_m":minimum_contact,"dry_approach_overlap_contacts":overlap_contacts,"failed_contacts":failed_contacts})
	check("legacy/rural seam supports actual feet in both directions",seam_out>100 and seam_back>100 and seam_unsupported==0,{"outward_frames":seam_out,"return_frames":seam_back,"unsupported_frames":seam_unsupported})
	var ok:=checks.all(func(row):return row.passed)
	var result:={"passed":ok,"checks":checks,"engine":Engine.get_version_info().string,"elapsed_wall_seconds":(Time.get_ticks_msec()-began)/1000.0,"scope":"Full main scene and production Player, one disclosed initial placement then keyboard walking; physical bridge ray contacts, no analytic grounding or later position edits. The 216m legacy boundary and shore bridge are crossed outward and back. Headless fixed simulation is not Android performance."}
	game.queue_free();await frames(12)
	FileAccess.open("res://build/terrain-quality-walk.json",FileAccess.WRITE).store_string(JSON.stringify(result,"\t"))
	print("OROM_TERRAIN_QUALITY_WALK_OK" if ok else "OROM_TERRAIN_QUALITY_WALK_FAILED");quit(0 if ok else 1)
