extends SceneTree
## One ordinary player placement on the old road. Walk into the actual
## house and the unobstructed yard; never reposition after starting.
const Main=preload("res://game/main.tscn")
const House=preload("res://game/bogiston_p023_home.gd")
const START:=Vector3(-250.0,34.07,846.35)
var main:Node3D
var tests:=0
var failures:=0
var physical_ticks:=0
var max_step:=0.0

func _initialize()->void:
	run.call_deferred()

func check(label:String, ok:bool,data:Variant="")->bool:
	tests+=1
	if not ok:failures+=1
	print(("PASS " if ok else "FAIL ")+label+" "+str(data))
	return ok

func physics_steps(count:int)->void:
	for step in count:await physics_frame

func key(on:bool)->void:
	var ev:=InputEventKey.new();ev.physical_keycode=KEY_W;ev.pressed=on
	Input.parse_input_event(ev);Input.flush_buffered_events()

func walk(to:Vector3)->bool:
	var previous:Vector3=main.player.global_position
	key(true)
	for index in 1200:
		var displacement:Vector3=to-main.player.global_position;displacement.y=0
		if displacement.length()<.145:
			key(false);await physics_steps(7)
			return main.player.is_on_floor() and not main.player.in_water
		main.player.yaw=atan2(-displacement.x,-displacement.z)
		await physics_frame
		var at:Vector3=main.player.global_position
		var step:=at.distance_to(previous)
		max_step=maxf(max_step,step)
		if step>.003:physical_ticks+=1
		previous=at
	key(false)
	print("blocked: ",main.player.global_position," target ",to)
	return false

func follow(home:Node3D,points:Array)->bool:
	for step:Vector3 in points:
		if not await walk(home.to_global(step)):return false
	return true

func hit(part:Node3D,from:Vector3,to:Vector3)->Dictionary:
	var q:=PhysicsRayQueryParameters3D.create(from,to,1,[main.player.get_rid()])
	var result:Dictionary=main.player.get_world_3d().direct_space_state.intersect_ray(q)
	if not result.is_empty() and part.is_ancestor_of(result.collider):return result
	return {}

func test_beds(plot:Node3D,home:Node3D)->bool:
	if plot.bed_centers.size()!=3:return false
	for marker:Vector3 in plot.bed_centers:
		var at:=home.to_global(marker)
		var support:=hit(home,at+Vector3.UP*.81,at+Vector3.UP*.21)
		if support.is_empty() or absf(support.position.y-at.y-.42)>.022:return false
	return true

func run()->void:
	root.size=Vector2i(1280,720)
	Engine.max_fps=0
	main=Main.instantiate()
	main.inspection=true
	root.add_child(main)
	main.frame_sampling_active=false
	main.player.enabled=false;main.player.set_physics_process(false)
	main.player.first_person=true
	main.player.position=START
	main.player.reset_motion()
	main._update_rural_observers()
	check("guard accepts the authored dry plot and future yard, not the existing road",
		House.dry_terrace(House.PAD) and House.dry_terrace(House.REAR_YARD)
		and not House.dry_terrace(Rect2(-251,845.8,2.0,1.0)))
	var world:Node3D=main.rural_world
	var plot:Node3D
	var infill:Node3D
	var waited:=false
	var deadline:=Time.get_ticks_msec()+32000
	while Time.get_ticks_msec()<deadline:
		await process_frame
		var site:Node3D=world.sites.get("bogiston")
		if not is_instance_valid(site):continue
		infill=site.get_node_or_null("BogistonInfill")
		if not is_instance_valid(infill):continue
		plot=infill.get_node_or_null("BogistonThirdHomestead")
		if not is_instance_valid(plot):continue
		if not plot.refused.is_empty():break
		# Separate stream children may build on different sub-steps.
		# Observe the combined readiness predicate before asserting it.
		if is_instance_valid(plot.home) and infill.houses.size()==2 \
				and infill.houses.has("bog_infill_01") and infill.houses.has("bog_infill_02"):break
		if is_instance_valid(plot.home):waited=true
	var old_ids:Array=infill.houses.keys() if is_instance_valid(infill) else []
	var new_present:bool=is_instance_valid(plot) and is_instance_valid(plot.home)
	if not check("original streaming creates one physical p023 home and retains both earlier infill homes",
		new_present and old_ids.size()==2 and old_ids.has("bog_infill_01") and old_ids.has("bog_infill_02"),
		{"p023_present":new_present,"earlier_homes":old_ids,"waited_for_older_homes":waited,
			"placement_refusal":plot.refused if is_instance_valid(plot) else "missing"}):
		await finish();return
	var home:Node3D=plot.home
	check("stable fictional home marker, no implicit occupant/animal or registered legacy home",
		home.get_meta("household","")== "household_p023" and str(home.name)=="bog_infill_03"
		and world.sites.bogiston.homes.size()==3
		and not main.rural_life.records.has("p023_n01")
		and not world.get_node("InfillHouseholds").records.has("p023_n01"))
	var meshes:=home.get_children().filter(func(n):return n is MeshInstance3D)
	var triangles:=0
	for m:MeshInstance3D in meshes:
		for s in m.mesh.get_surface_count():triangles+=m.mesh.surface_get_array_index_len(s)/3
	var boxes:int=home.get_child(0).get_child_count()
	check("bounded actual geometry: two world meshes and no more than 30 physical primitive boxes",
		meshes.size()==2 and boxes>=12 and boxes<=30 and triangles<=2400,{"triangles":triangles,"boxes":boxes})
	var inside:=home.to_global(Vector3(1.2,0,-.85))
	var outside:=Vector3(-294.0,34.0,842.7)
	check("cover is solid above the house and absent from usable future yard",
		world.under_roof(inside+Vector3.UP*.78)
		and not hit(home,inside+Vector3.UP*3.8,inside+Vector3.UP*1.8).is_empty()
		and not world.under_roof(outside+Vector3.UP*.74))
	check("each of three sleeping places has distinct native support",test_beds(plot,home))
	main.player.enabled=true;main.player.set_physics_process(true)
	await physics_steps(12)
	check("walk from unmodified old spine, through apron and doorway into living hall",
		await follow(home,[Vector3(2.45,0,-8.72),Vector3(2.45,0,-5.75),Vector3(2.45,0,-2.42)]),
		home.to_local(main.player.global_position))
	check("walk from the hall around the privacy divider into sleeping area",
		await follow(home,[Vector3(0,0,-2.05),Vector3(0,0,.62),Vector3(-1.58,0,1.40)]),
		home.to_local(main.player.global_position))
	if check("return along a walkable approach to the real living seat",
		await follow(home,[Vector3(-1.58,0,.44),Vector3(0,0,-1.56),Vector3(2.06,0,-.60)])):
		var seat:Node3D=home.get_node("bog_p023_living_seat")
		var direction:Vector3=seat.global_position+Vector3.UP*.25-main.player.camera.global_position
		main.player.yaw=atan2(-direction.x,-direction.z)
		main.player.pitch=atan2(direction.y,Vector2(direction.x,direction.z).length())
		await physics_steps(26)
		main.interaction.refresh_context()
		var sat:bool=main.interaction.target==seat and main.interaction.execute(&"sit") and main.player.sitting
		check("normal contextual sit and stand work",sat and main.interaction.execute(&"stand") and not main.player.sitting)
		await physics_steps(10)
	check("exit through the real entrance; reach the unobstructed future yard on existing terrain",
		await follow(home,[Vector3(2.06,0,-1.70),Vector3(2.45,0,-2.42),Vector3(2.45,0,-7.82)])
		and await walk(Vector3(-269.65,34.0,846.35))
		and await walk(Vector3(-269.65,34.0,838.55))
		and await walk(Vector3(-294.1,34.0,838.55))
		and await walk(outside),main.player.global_position)
	check("room-to-yard ordinary walk remains continuous, original rural validators intact",
		physical_ticks>500 and max_step<.20 and main.rural_life._validate_saved(main.rural_life.save_state()),
		{"active_ticks":physical_ticks,"peak_step_m":max_step})
	await finish()

func finish()->void:
	key(false);main.queue_free()
	await physics_steps(3)
	print("OROM_P023_HOME_"+("OK" if failures==0 else "FAIL")+" "+str({"checks":tests,"failures":failures}))
	quit(0 if failures==0 else 1)
