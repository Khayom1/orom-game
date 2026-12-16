extends SceneTree
## A real shipped main-scene foot journey from the new lane into its shelter.
## One initial placement only, followed by W, gaze, and actual sit/stand.
const Scene=preload("res://game/main.tscn")
const Rural=preload("res://game/rural_layout.gd")
var game:Node3D
var checks:Array[Dictionary]=[]
var start:=0
var samples:=0
var contacts:=0
var resident_peak:=0
var physical_peak:=0
var decor_peak:=0
var stream_bytes_peak:=0
var max_step:=0.0
var max_support_error:=0.0
var wet:=false
var metres:=0.0
var travelled_cells:={}

func _initialize()->void:_run.call_deferred()
func check(label:String,ok:bool,detail:Variant=null)->bool:
	checks.append({"test":label,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))
	return ok
func frames(count:int)->void:
	for i in count:await physics_frame
func forward(pressed:bool)->void:
	var e:=InputEventKey.new();e.physical_keycode=KEY_W;e.pressed=pressed
	Input.parse_input_event(e);Input.flush_buffered_events()
func walk(to:Vector3,max_ticks:int)->bool:
	var previous:Vector3=game.player.global_position
	forward(true)
	for step in max_ticks:
		var offset:Vector3=to-game.player.global_position
		offset.y=0
		if offset.length()<.19:
			forward(false)
			await frames(10)
			return true
		game.player.yaw=atan2(-offset.x,-offset.z)
		await physics_frame
		var at:Vector3=game.player.global_position
		var stride:=Vector2(at.x-previous.x,at.z-previous.z).length()
		metres+=stride;max_step=maxf(max_step,at.distance_to(previous));previous=at
		wet=wet or game.player.in_water or game.player.swimming
		if step%14==0 and stride>.006:
			samples+=1
			var origin:=at+Vector3.UP*.25
			var ray:=PhysicsRayQueryParameters3D.create(origin,at-Vector3.UP*.5,1)
			ray.exclude=[game.player.get_rid()]
			var hit:Dictionary=game.player.get_world_3d().direct_space_state.intersect_ray(ray)
			var yes:bool=game.player.is_on_floor() and game.world_stream.is_ground_ready(at) and not hit.is_empty()
			if yes:
				contacts+=1
				max_support_error=maxf(max_support_error,absf(at.y-hit.position.y))
				travelled_cells[game.world_stream.cell_for(at)]=true
			var state:Dictionary=game.world_stream.diagnostics()
			resident_peak=maxi(resident_peak,int(state.resident_cells))
			physical_peak=maxi(physical_peak,int(state.physics_cells))
			decor_peak=maxi(decor_peak,int(game.rural_world.diagnostics().decor_cells))
			stream_bytes_peak=maxi(stream_bytes_peak,int(state.estimated_array_bytes))
	forward(false)
	return false

func _run()->void:
	start=Time.get_ticks_msec();root.size=Vector2i(1280,720)
	game=Scene.instantiate();game.inspection=true;root.add_child(game)
	game.frame_sampling_active=false;Engine.max_fps=0
	var spawn:=Vector3(460,126.725,1899)
	game.player.enabled=false;game.player.set_physics_process(false)
	game.player.position=spawn
	game.player.reset_motion();game._update_rural_observers()
	var deadline:=Time.get_ticks_msec()+20000
	while (not game.world_stream.is_area_ready(spawn,14) or not game.rural_world._landmark_nodes.has("ridge_shelter")) and Time.get_ticks_msec()<deadline:
		await process_frame
	if not check("actual Main attaches terrain and new shelter near the upper lane",
			game.world_stream.is_area_ready(spawn,14) and game.rural_world._landmark_nodes.has("ridge_shelter")):
		await finish()
		return
	var shelter:Node3D=game.rural_world._landmark_nodes["ridge_shelter"]
	var seats:=Array(shelter.get_children()).filter(func(n):return n.is_in_group("orom_seat"))
	if not check("shelter has real physical structure and two context-accessible seats",
			seats.size()==2 and shelter.get_child(0) is StaticBody3D and shelter.get_child(0).get_child_count()>=9):
		await finish()
		return
	var markers: Array[Dictionary]=game.products.phone.map_points()
	var named:=0
	for stop in Rural.RIDGE_STOPS:
		if markers.any(func(item):return item.id==stop.id and item.position==stop.position):
			named+=1
	check("actual phone map provider exposes all three correct world destinations",named==3,named)
	var seat:Node3D=seats[0]
	game.player.enabled=true;game.player.set_physics_process(true);await frames(12)
	var arrived:=true
	for to in [Vector3(421,0,1925),Vector3(373,0,1942),Vector3(370,0,1948),seat.global_position-Vector3(0,0,1.40)]:
		arrived=await walk(to,2800)
		if not arrived:break
	check("a continuous shipped W-input journey from the new lane reaches the new shelter",
		arrived and metres>100.0 and max_step<.25 and travelled_cells.size()>=2,
		{"m":metres,"max_step":max_step,"cells":travelled_cells.size(),"at":game.player.global_position})
	check("physics contact stays continuous without entering the stream",
		not wet and samples>60 and float(contacts)/maxi(1,samples)>=.98 and max_support_error<.08,
		{"native_hits":contacts,"samples":samples,"max_gap_m":max_support_error})
	check("active streamed terrain, collisions and decoration stay within shipped caps",
		resident_peak>0 and resident_peak<=384 and physical_peak>0 and physical_peak<=240 and decor_peak<=96,
		{"resident":resident_peak,"physical":physical_peak,"decor":decor_peak,"estimated_stream_array_bytes_peak":stream_bytes_peak})
	# Point the real camera at the actual seat, never inject a fake target.
	game.player.first_person=true
	await frames(25)
	var aim:Vector3=seat.global_position+Vector3.UP*.25-game.player.camera.global_position
	game.player.yaw=atan2(-aim.x,-aim.z)
	game.player.pitch=atan2(aim.y,Vector2(aim.x,aim.z).length())
	await frames(20)
	game.interaction.refresh_context()
	var offered:bool=game.interaction.action==&"sit" and is_instance_valid(game.interaction.target) and shelter.is_ancestor_of(game.interaction.target)
	var sat:bool=offered and game.interaction.execute(&"sit") and game.player.sitting
	check("the player can use the actual shelter seat via the context action",sat,
		{"action":str(game.interaction.action),"position":game.player.global_position})
	var stood:bool=sat and game.interaction.execute(&"stand") and not game.player.sitting
	check("the standard stand action leaves the player on the new accessible pad",stood)
	await finish()

func finish()->void:
	game.soundscape.shutdown()
	var deadline:=Time.get_ticks_msec()+1600
	while not game.soundscape.playbacks_retired() and Time.get_ticks_msec()<deadline:await process_frame
	check("native audio retires before main-scene teardown",game.soundscape.playbacks_retired())
	var result:={"passed":checks.all(func(entry):return entry.passed),"checks":checks,
		"engine":Engine.get_version_info().string,"wall_ms":Time.get_ticks_msec()-start,
		"scope":"Shipped full main scene with one initialized spawn, keyboard movement, native terrain/seat and collision. Fixed simulation on Linux headless is not rendered or Galaxy A35 FPS."}
	game.queue_free();await frames(12)
	var output:=FileAccess.open("res://build/upper-watershed-walk.json",FileAccess.WRITE)
	output.store_string(JSON.stringify(result,"\t",true,true));output.close()
	print("OROM_UPPER_WATERSHED_WALK_OK" if result.passed else "OROM_UPPER_WATERSHED_WALK_FAIL")
	quit(0 if result.passed else 1)
