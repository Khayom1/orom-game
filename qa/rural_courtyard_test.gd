extends SceneTree
## Exact main-scene regression: freshly baked variants stream, support normal
## W movement, preserve existing entry/door identity and allow actual rest.
const Main = preload("res://game/main.tscn")
const Layout = preload("res://game/rural_layout.gd")
const CASES := [
	{"site":"bogiston","home":"bog_home_02","seat":"bog_home_02_ayvan_1","roof":true,
		"approach":Vector3(1.57,0,-9.91),"probe":Vector3(2.25,0,-9.34)},
	{"site":"chashmasor","home":"cha_home_02","seat":"cha_home_02_court_2","roof":false,
		"approach":Vector3(2.29,0,-8.23),"probe":Vector3(2.25,0,-9.34)}
]
var game:Node3D
var failures:=0
var checks:=0
var steps:=0
var maximum_gap:=0.0

func _initialize()->void:
	run.call_deferred()

func check(label:String,ok:bool,value:Variant="")->bool:
	checks+=1
	if not ok:failures+=1
	print(("PASS " if ok else "FAIL ")+label+" "+str(value))
	return ok

func frames(n:int)->void:
	for i in n:await physics_frame

func ray(from:Vector3,to:Vector3)->Dictionary:
	var query:=PhysicsRayQueryParameters3D.create(from,to,1,[game.player.get_rid()])
	return game.player.get_world_3d().direct_space_state.intersect_ray(query)

func support(hit:Dictionary,home:Node3D)->bool:
	return not hit.is_empty() and home.is_ancestor_of(hit.collider)

func move_event(held:bool)->void:
	var input:=InputEventKey.new();input.physical_keycode=KEY_W;input.pressed=held
	Input.parse_input_event(input);Input.flush_buffered_events()

func walk(to:Vector3)->bool:
	move_event(true)
	var last:Vector3=game.player.global_position
	for tick in 560:
		var direction:Vector3=to-game.player.global_position
		direction.y=0
		if direction.length()<.13:
			move_event(false)
			await frames(10)
			return game.player.is_on_floor() and not game.player.in_water
		game.player.yaw=atan2(-direction.x,-direction.z)
		await physics_frame
		var at:Vector3=game.player.global_position
		var travel:=last.distance_to(at)
		if travel>.004:steps+=1
		maximum_gap=maxf(maximum_gap,travel)
		last=at
	move_event(false)
	return false

func triangles(mesh:ArrayMesh)->int:
	var total:=0
	for i in mesh.get_surface_count():
		total+=mesh.surface_get_array_index_len(i)
	return floori(float(total)/3.0)

func inspect_case(row:Dictionary)->void:
	game=Main.instantiate()
	game.inspection=true
	root.add_child(game)
	game.frame_sampling_active=false
	var village:Dictionary=Layout.VILLAGES.filter(func(r):return r.id==row.site)[0]
	var definition:Dictionary=village.homes.filter(func(r):return r.id==row.home)[0]
	var mid:Vector2=definition.center
	var yaw:=PI/2.0 if mid.x>village.center.x else -PI/2.0
	var start:=Vector3(mid.x,village.level,mid.y)+Basis(Vector3.UP,yaw)*Vector3(-3.61,.07,-10.95)
	game.player.enabled=false;game.player.set_physics_process(false)
	game.player.first_person=true
	game.player.position=start
	game.player.reset_motion()
	game._update_rural_observers()
	var deadline:=Time.get_ticks_msec()+24000
	while (not game.world_stream.is_area_ready(start,14) or not game.rural_world.sites.has(row.site)) and Time.get_ticks_msec()<deadline:
		await process_frame
	if not check(row.site+"/streamed via Main",game.rural_world.sites.has(row.site) and game.world_stream.is_area_ready(start,14)):
		return
	var site:Node3D=game.rural_world.sites[row.site]
	var home:Node3D=site.get_node(row.home)
	var seat:Node3D=home.get_node_or_null(row.seat)
	var existing:Dictionary=site.homes[1]
	var context_only:=home.get_children().filter(func(item):return item.is_in_group("orom_seat") and (str(item.name).contains("_ayvan_") or str(item.name).contains("_court_")))
	if not check(row.site+"/2 player seats; NPC chair/bed/anchor registry unchanged",is_instance_valid(seat)
		and context_only.size()==2 and context_only.has(seat)
		and existing.seats.size()==4 and existing.seats[2].id==row.home+"_porch_a"
		and (existing.seats[2].feet as Vector3).distance_to(home.to_global(Vector3(1.82,.02,-6.43)))<.001
		and (existing.entry as Vector3).distance_to(home.to_global(Vector3(-3.6,.02,-6.0)))<.001
		and (existing.yard as Vector3).distance_to(home.to_global(Vector3(-3.6,.02,-9.0)))<.001
		and existing.beds.size()==2 and existing.beds[0].id==row.home+"_bed_1" and site.doors.size()==10):
		return
	var meshes:=home.find_children("*","MeshInstance3D",false,false)
	var neighbor:Node3D=site.buildings[0]
	var old_meshes:=neighbor.find_children("*","MeshInstance3D",false,false)
	var totals:Array[int]=[]
	var extra_triangles:=0
	for endings:Array in [["_04.res","_00.res"],["_05.res","_01.res"]]:
		var changed:=meshes.filter(func(n):return n.mesh.resource_path.ends_with(row.site+endings[0]))
		var existing_layer:=old_meshes.filter(func(n):return n.mesh.resource_path.ends_with(row.site+endings[1]))
		totals.append(changed[0].mesh.get_surface_count()-existing_layer[0].mesh.get_surface_count()
			if changed.size()==1 and existing_layer.size()==1 else -99)
		if changed.size()==1 and existing_layer.size()==1:
			extra_triangles+=triangles(changed[0].mesh)-triangles(existing_layer[0].mesh)
	var primitives:int=home.get_child(0).get_child_count()-neighbor.get_child(0).get_child_count()
	check(row.site+"/baked visual delta uses the same material surfaces and bounded collision",
		totals==[0,0] and extra_triangles>0 and extra_triangles<=2300 and primitives>0 and primitives<=11,
		{"extra_surfaces":totals,"extra_triangles":extra_triangles,"extra_box_shapes":primitives})
	await frames(2)
	var probe:=home.to_global(row.probe)
	var ground:=ray(probe+Vector3.UP*.32,probe-Vector3.UP*.10)
	var overhead:=ray(probe+Vector3.UP*4.0,probe+Vector3.UP*1.85)
	check(row.site+"/physical flush floor",support(ground,home) and absf(ground.position.y-village.level-.018)<.01)
	check(row.site+"/physical roof and live weather agree (open court is exposed)",
		support(overhead,home)==row.roof and game.rural_world.under_roof(probe+Vector3.UP*.8)==row.roof)
	var seat_basis:=Basis(Vector3.UP,float(seat.get_meta("facing")))
	var bench:=seat.global_position+seat_basis*Vector3(0,0,.75)
	var bench_hit:=ray(bench+Vector3.UP*.86,bench+Vector3.UP*.29)
	check(row.site+"/bench genuinely solid",support(bench_hit,home) and absf(bench_hit.position.y-village.level-.658)<.04)
	game.player.enabled=true;game.player.set_physics_process(true)
	await frames(16)
	var arrived:=true
	for at:Vector3 in [Vector3(-3.6,0,-8.93),Vector3(.32,0,-8.93),row.approach]:
		if not await walk(home.to_global(at)):
			arrived=false
			break
	if check(row.site+"/ordinary movement reaches courtyard",arrived and steps>50,
		{"at":game.player.global_position,"local":home.to_local(game.player.global_position),"steps":steps}):
		var aim:Vector3=seat.global_position+Vector3.UP*.25-game.player.camera.global_position
		game.player.yaw=atan2(-aim.x,-aim.z)
		game.player.pitch=atan2(aim.y,Vector2(aim.x,aim.z).length())
		await frames(28)
		game.interaction.refresh_context()
		var sat:bool=game.interaction.target==seat and game.interaction.execute(&"sit") and game.player.sitting
		check(row.site+"/normal context sit",sat,{"action":game.interaction.action,"at":game.player.global_position})
		var stood:bool=sat and game.interaction.execute(&"stand") and not game.player.sitting
		await frames(12)
		check(row.site+"/stand and exit without clipping",stood and game.player.is_on_floor()
			and await walk(home.to_global(Vector3(0,0,-8.92))) and await walk(start))
	# Original stable door remains physically interactable and is not relocated.
	var original:Node3D=site.doors[3]
	check(row.site+"/original entry unchanged",original.get_parent()==home
		and original.position.distance_to(Vector3(-3.6,0,-5.36))<.001)

func run()->void:
	root.size=Vector2i(1280,720)
	Engine.max_fps=0
	for row:Dictionary in CASES:
		await inspect_case(row)
		game.queue_free()
		await frames(4)
	check("continuous short player strides",maximum_gap<.25,maximum_gap)
	print("OROM_COURTYARDS_"+("OK" if failures==0 else "FAIL")+" "+str({"checks":checks,"failures":failures}))
	quit(0 if failures==0 else 1)
