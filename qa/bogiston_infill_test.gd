extends SceneTree
## One player placement on the original road. Real ground, streamed doorside
## approaches, living rooms and sleeping alcoves are witnessed via the game.
const Main=preload("res://game/main.tscn")
const Plots=preload("res://game/rural_home_plots.gd")
const SPINE:=Vector3(-250,34.07,800)
var game:Node3D
var steps:=0
var longest:=0.0
var ok:=0
var failed:=0

func _initialize()->void:
	run.call_deferred()

func check(label:String,success:bool,value:Variant="")->bool:
	if success:ok+=1
	else:failed+=1
	print(("PASS " if success else "FAIL ")+label+" "+str(value))
	return success

func frames(n:int)->void:
	for i in n:await physics_frame

func hold_w(pressed:bool)->void:
	var key:=InputEventKey.new();key.physical_keycode=KEY_W;key.pressed=pressed
	Input.parse_input_event(key);Input.flush_buffered_events()

func walk(to:Vector3)->bool:
	var last:Vector3=game.player.global_position
	hold_w(true)
	for tick in 1500:
		var want:Vector3=to-game.player.global_position
		want.y=0.0
		if want.length()<.14:
			hold_w(false)
			await frames(8)
			return game.player.is_on_floor() and not game.player.in_water
		game.player.yaw=atan2(-want.x,-want.z)
		await physics_frame
		var at:Vector3=game.player.global_position
		var span:=at.distance_to(last)
		if span>.003:steps+=1
		longest=maxf(longest,span)
		last=at
	hold_w(false)
	return false

func path(home:Node3D,waypoints:Array)->bool:
	for local:Vector3 in waypoints:
		if not await walk(home.to_global(local)):
			print("blocked route at ",home.to_local(game.player.global_position)," want ",local)
			return false
	return true

func look_at_seat(seat:Node3D)->void:
	var direction:Vector3=seat.global_position+Vector3.UP*.25-game.player.camera.global_position
	game.player.yaw=atan2(-direction.x,-direction.z)
	game.player.pitch=atan2(direction.y,Vector2(direction.x,direction.z).length())
	await frames(30)
	game.interaction.refresh_context()

func hit_house(from:Vector3,to:Vector3,house:Node3D)->bool:
	var query:=PhysicsRayQueryParameters3D.create(from,to,1,[game.player.get_rid()])
	var hit:Dictionary=game.player.get_world_3d().direct_space_state.intersect_ray(query)
	return not hit.is_empty() and house.is_ancestor_of(hit.collider)

func test_home(plots:Node3D,row:Dictionary)->void:
	var home:Node3D=plots.houses[row.id]
	var door:float=row.entry_x
	var bench:float=1.9 if door<0 else -1.9
	var room:Vector3=home.to_global(Vector3(bench,0,1.39))
	var footprints:=home.get_children().filter(func(n):return n is MeshInstance3D)
	var total_indices:=0
	for n:MeshInstance3D in footprints:
		for s in n.mesh.get_surface_count():total_indices+=n.mesh.surface_get_array_index_len(s)
	check(row.id+"/real geometry, owned marker, bounded batches and primitive shapes",
		home.get_meta("household")==row.household and footprints.size()==2 and total_indices/3>250
		and total_indices/3<1450 and home.get_child(0).get_child_count()<=26,
		{"triangles":total_indices/3,"boxes":home.get_child(0).get_child_count()})
	check(row.id+"/solid roof and actual native weather cover",
		game.rural_world.under_roof(room+Vector3.UP*.7) and hit_house(room+Vector3.UP*4.9,room+Vector3.UP*1.95,home)
		and not game.rural_world.under_roof(SPINE+Vector3.UP*.7))
	var bed:=home.to_global(Vector3(-bench,0,2.94))
	check(row.id+"/bed physical support",
		hit_house(bed+Vector3.UP*.91,bed+Vector3.UP*.24,home))
	if not check(row.id+"/ordinary foot route from old road into the raised hall",
		await path(home,[Vector3(door,0,-8.80),Vector3(door,0,-6.12),Vector3(door,0,-2.76)]),
		home.to_local(game.player.global_position)):
		return
	check(row.id+"/sleeping alcove reachable around solid privacy wall",
		await path(home,[Vector3(0,0,-2.76),Vector3(0,0,.06),Vector3(-bench,0,.06),Vector3(-bench,0,1.42)]))
	if check(row.id+"/return through the interior to the actual living bench",
		await path(home,[Vector3(-bench,0,.06),Vector3(0,0,.06),Vector3(bench,0,.06),Vector3(bench,0,1.18)])):
		var seat:Node3D=home.get_node(str(row.id)+"_indoors")
		await look_at_seat(seat)
		var sat:bool=game.interaction.target==seat and game.interaction.execute(&"sit") and game.player.sitting
		check(row.id+"/use the regular contextual sit and stand",sat and game.interaction.execute(&"stand") and not game.player.sitting)
		await frames(10)
	check(row.id+"/unobstructed exit back to the old spine",
		await path(home,[Vector3(bench,0,.06),Vector3(0,0,.06),Vector3(0,0,-2.76),Vector3(door,0,-2.76),Vector3(door,0,-8.72)]) and await walk(SPINE))

func run()->void:
	root.size=Vector2i(1280,720)
	Engine.max_fps=0
	game=Main.instantiate();game.inspection=true;root.add_child(game)
	game.frame_sampling_active=false
	game.player.enabled=false;game.player.set_physics_process(false)
	game.player.first_person=true;game.player.position=SPINE;game.player.reset_motion()
	game._update_rural_observers()
	var fake:Dictionary=Plots.PLOTS[0].duplicate()
	fake.center=Vector2(SPINE.x,SPINE.z)
	check("terrain survey accepts both existing-grade plots but refuses an obstruction on old road",
		Plots.dry_terrace(Plots.PLOTS[0]) and Plots.dry_terrace(Plots.PLOTS[1]) and not Plots.dry_terrace(fake))
	var w:Node3D=game.rural_world
	var plots:Node3D
	var deadline:=Time.get_ticks_msec()+26000
	while Time.get_ticks_msec()<deadline:
		await process_frame
		if w.sites.has("bogiston"):
			plots=w.sites.bogiston.get_node_or_null("BogistonInfill")
			if is_instance_valid(plots) and (plots.houses.size()==2 or not plots.rejected.is_empty()):break
	if not check("existing stream creates exactly two homes on real prepared ground",
		is_instance_valid(plots) and plots.houses.size()==2 and plots.rejected.is_empty(),
		plots.rejected if is_instance_valid(plots) else "missing"):
		await finish();return
	game.player.enabled=true;game.player.set_physics_process(true)
	await frames(12)
	for plot:Dictionary in Plots.PLOTS:
		await test_home(plots,plot)
	check("all original family records, houses and doors remain in the old registries",
		w.sites.bogiston.homes.size()==3 and w.sites.bogiston.doors.size()==10
		and game.rural_life.records.size()==12 and game.rural_life._validate_saved(game.rural_life.save_state()))
	check("ordinary continuous walking, no reposition or unsupported drop",steps>450 and longest<.24,longest)
	await finish()

func finish()->void:
	game.queue_free()
	await frames(4)
	print("OROM_BOGISTON_INFILL_"+("OK" if failed==0 else "FAIL")+" "+str({"checks":ok+failed,"failures":failed}))
	quit(0 if failed==0 else 1)
