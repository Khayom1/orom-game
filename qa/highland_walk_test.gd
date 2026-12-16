extends SceneTree
## Matched ordinary Main, collision, joystick and context route. The optional
## legacy mode uses the very same fixture on the pinned pre-extension tree.
const MainScene=preload("res://game/main.tscn")
const Rural=preload("res://game/rural_layout.gd")
const OLD_EDGE:=2024.0
const STOP_ID:="highland_shepherd_rest"
const ROUTE:=[Vector2(288,1976),Vector2(294,1986),Vector2(289,2004),Vector2(282,2024),
	Vector2(278,2046),Vector2(274,2066),Vector2(267,2090),Vector2(264,2112.0),Vector2(263.37,2115.18)]
var game:Node3D
var checks:Array[bool]=[]
var touch_origin:=Vector2.ZERO
var supported:=0
var samples:=0
var wet:=false
var distance:=0.0
var north_of_old:=0.0
var max_gap:=0.0
var max_step:=0.0
var max_z:=0.0
var resident_peak:=0
var collision_peak:=0
var decor_peak:=0
var max_array_bytes:=0
var cells:Dictionary={}

func _initialize()->void:_run.call_deferred()

func accept(label:String,value:bool,detail:Variant=null)->bool:
	checks.append(value)
	print(("PASS " if value else "FAIL ")+label+" "+str(detail))
	return value

func ticks(n:int)->void:
	for _i in n:await physics_frame

func touch(index:int,at:Vector2,down:bool)->void:
	var event:=InputEventScreenTouch.new()
	event.index=index;event.position=at;event.pressed=down
	Input.parse_input_event(event);Input.flush_buffered_events()

func motion(enabled:bool)->void:
	touch_origin=game.controls.stick_rest()
	touch(0,touch_origin,enabled)
	if enabled:
		var event:=InputEventScreenDrag.new()
		event.index=0
		event.position=touch_origin+Vector2.UP*(.71*game.controls.STICK_RADIUS*game.controls.control_scale())
		event.relative=event.position-touch_origin
		Input.parse_input_event(event);Input.flush_buffered_events()

func walk(to:Vector2)->bool:
	var previous:Vector3=game.player.position
	var since:=0
	var closest:=INF
	motion(true)
	for i in 1250:
		var at:Vector3=game.player.position
		var delta:=to-Vector2(at.x,at.z)
		if delta.length()<.22:
			motion(false)
			await ticks(10)
			return true
		if delta.length()<closest-.025:
			since=0;closest=delta.length()
		else: since+=1
		if since>160: break
		game.player.yaw=atan2(-delta.x,-delta.y)
		await physics_frame
		at=game.player.position
		var stride:=Vector2(at.x-previous.x,at.z-previous.z).length()
		distance+=stride
		if at.z>OLD_EDGE:north_of_old+=stride
		max_step=maxf(max_step,at.distance_to(previous))
		max_z=maxf(max_z,at.z)
		previous=at
		wet=wet or game.player.in_water
		if i%8==0 and stride>.008:
			samples+=1
			var ray:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*.32,at-Vector3.UP*.60,1)
			var hit:Dictionary=game.player.get_world_3d().direct_space_state.intersect_ray(ray)
			if game.player.is_on_floor() and game.world_stream.is_ground_ready(at) and not hit.is_empty():
				supported+=1
				max_gap=maxf(max_gap,absf(at.y-hit.position.y))
				cells[game.world_stream.cell_for(at)]=1
			var stream:Dictionary=game.world_stream.diagnostics()
			resident_peak=maxi(resident_peak,stream.resident_cells)
			collision_peak=maxi(collision_peak,stream.physics_cells)
			decor_peak=maxi(decor_peak,game.rural_world.diagnostics().decor_cells)
			max_array_bytes=maxi(max_array_bytes,stream.estimated_array_bytes)
	motion(false)
	return false

func _run()->void:
	var legacy:bool="--expect-legacy-wall" in OS.get_cmdline_user_args()
	root.size=Vector2i(1280,720)
	game=MainScene.instantiate()
	game.inspection=true
	root.add_child(game)
	game.frame_sampling_active=false
	Engine.max_fps=0
	var spawn:=Vector3(280,Rural.height(280,1970)+.12,1970)
	game.player.enabled=false
	game.player.set_physics_process(false)
	game.player.position=spawn
	game.player.reset_motion()
	game._update_rural_observers()
	var deadline:=Time.get_ticks_msec()+20000
	while not game.world_stream.is_area_ready(spawn,14) and Time.get_ticks_msec()<deadline:
		await process_frame
	if not accept("exact original ridge spawn attaches physical terrain",game.world_stream.is_area_ready(spawn,14)):
		await finish(legacy)
		return
	game.player.enabled=true
	game.player.set_physics_process(true)
	await ticks(16)
	var arrived:=true
	for target in ROUTE:
		arrived=await walk(target)
		if not arrived:
			print("blocked toward ",target)
			break
	if legacy:
		accept("same ordinary corridor reaches but cannot cross former boundary",
			not arrived and max_z>2022 and max_z<OLD_EDGE+.10 and not wet and game.player.jump_count==0,
			{"max_z":max_z,"walk_m":distance})
		await finish(legacy)
		return
	accept("actual continuous thumbstick trip enters new pasture from original world",
		arrived and north_of_old>88.0 and distance>146.0 and max_z>2114.5 and max_step<.12
		and game.player.jump_count==0 and not wet,
		{"end":game.player.position,"metres":distance,"new_footprint_m":north_of_old,
		"max_z":max_z,"largest_step_m":max_step})
	accept("actual floor support and resident caps preserved in both extra chunk rows",
		samples>300 and float(supported)/maxi(1,samples)>=.98 and max_gap<.12 and cells.size()>=3
		and resident_peak<=384 and collision_peak<=240 and decor_peak<=96,
		{"ticks_supported":supported,"sampled":samples,"largest_floor_gap_m":max_gap,
		"physical_cells_walked":cells.size(),"resident_peak":resident_peak,"physics_peak":collision_peak,
		"decor_peak":decor_peak,"stream_estimated_array_bytes_peak":max_array_bytes})
	var places:Array[Dictionary]=game.products.phone.map_points()
	accept("live phone map publishes the actual shepherd stop",
		places.any(func(row):return row.id==STOP_ID and row.position.z>OLD_EDGE))
	var shelter:Node3D=game.rural_world._landmark_nodes.get(STOP_ID)
	if not accept("streamed landmark loaded in real Main",is_instance_valid(shelter)):
		await finish(legacy)
		return
	var art:=shelter.get_node_or_null("RuralHighlandStop") as MeshInstance3D
	var physics:=shelter.get_child(0) as StaticBody3D
	var seats:=shelter.get_children().filter(func(n):return n.is_in_group("orom_seat"))
	var faces:=0 if art==null else art.mesh.get_faces().size()/3
	accept("functional stop has bounded original geometry and static colliders",faces>150 and faces<2600
		and art.mesh.get_surface_count()<=3 and physics!=null and physics.get_child_count()==15 and seats.size()==2,
		{"triangles":faces,"shapes":physics.get_child_count() if physics!=null else 0,"seats":seats.size()})
	var roof:=PhysicsRayQueryParameters3D.create(shelter.position+Vector3(0,6,0),shelter.position+Vector3(0,.2,0),1)
	var cover:Dictionary=game.player.get_world_3d().direct_space_state.intersect_ray(roof)
	accept("roof has actual collision above standing clearance",
		not cover.is_empty() and cover.collider==physics and cover.position.y-shelter.position.y>2.65)
	if seats.size()!=2 or not arrived:
		await finish(legacy)
		return
	var seat:Node3D=seats[0]
	game.player.first_person=true
	await ticks(24)
	var aim:Vector3=seat.global_position+Vector3.UP*.25-game.player.camera.global_position
	game.player.yaw=atan2(-aim.x,-aim.z)
	game.player.pitch=atan2(aim.y,Vector2(aim.x,aim.z).length())
	await ticks(16)
	game.interaction.refresh_context()
	var offered:bool=game.interaction.action==&"sit" and game.interaction.target==seat
	var button:Vector2=game.controls.action_centers()[&"context"]
	if offered:
		touch(1,button,true)
		touch(1,button,false)
	await ticks(6)
	var sat:bool=game.player.sitting
	game.interaction.refresh_context()
	if sat and game.interaction.action==&"stand":
		touch(1,button,true)
		touch(1,button,false)
	await ticks(14)
	accept("normal context button seats player under the roof and stands safely",
		offered and sat and not game.player.sitting and game.player.is_on_floor(),
		{"offered":offered,"sat":sat,"position":game.player.position})
	await finish(legacy)

func finish(legacy:bool)->void:
	game.soundscape.shutdown()
	var deadline:=Time.get_ticks_msec()+1600
	while not game.soundscape.playbacks_retired() and Time.get_ticks_msec()<deadline:
		await process_frame
	var ok:=checks.all(func(check):return check)
	game.queue_free()
	await ticks(12)
	print("OROM_HIGHLAND_WALK_",("OK" if ok else "FAIL")," legacy=",legacy,
		" engine=",Engine.get_version_info().string)
	quit(0 if ok else 1)
