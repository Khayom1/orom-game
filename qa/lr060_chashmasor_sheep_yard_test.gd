extends SceneTree
## Ordinary Main, with one isolated test pen placed only after collision preflight.
const Main=preload("res://game/main.tscn")
const Pen=preload("res://game/lr060_chashmasor_sheep_yard.gd")
const START:=Vector3(296.58,92.08,1517.68)
var game:Node3D
var tests:=0
var failures:=0
var steps:=0
var longest:=0.0

func _initialize()->void:
	run.call_deferred()

func check(label:String,valid:bool,detail:Variant="")->bool:
	tests+=1
	if not valid:failures+=1
	print(("PASS " if valid else "FAIL ")+label+" "+str(detail))
	return valid

func ticks(n:int)->void:
	for index in n:await physics_frame

func set_walk(on:bool)->void:
	var ev:=InputEventKey.new();ev.physical_keycode=KEY_W;ev.pressed=on
	Input.parse_input_event(ev);Input.flush_buffered_events()

func walk(target:Vector3)->bool:
	var prev:Vector3=game.player.global_position
	set_walk(true)
	for index in 1000:
		var d:Vector3=target-game.player.global_position;d.y=0.0
		if d.length()<.15:
			set_walk(false);await ticks(8)
			return game.player.is_on_floor() and not game.player.in_water
		game.player.yaw=atan2(-d.x,-d.z)
		await physics_frame
		var at:Vector3=game.player.global_position
		var distance:=at.distance_to(prev)
		if distance>.003:steps+=1
		longest=maxf(longest,distance)
		prev=at
	set_walk(false)
	print("blocked at ",game.player.global_position," for ",target)
	return false

func look(node:Node3D)->void:
	var direction:Vector3=node.interaction_point()-game.player.camera.global_position
	game.player.yaw=atan2(-direction.x,-direction.z)
	game.player.pitch=atan2(direction.y,Vector2(direction.x,direction.z).length())
	await ticks(22)
	game.interaction.refresh_context()

func hit(owner:Node3D,start:Vector3,end:Vector3,mask:int)->bool:
	var ray:=PhysicsRayQueryParameters3D.create(start,end,mask,[game.player.get_rid()])
	var item:Dictionary=game.player.get_world_3d().direct_space_state.intersect_ray(ray)
	return not item.is_empty() and owner.is_ancestor_of(item.collider)

func goats()->Array[String]:
	var state:Dictionary=game.rural_fauna.capture_state()
	var ids:Array[String]=[]
	for row:Dictionary in state.goats:ids.append(str(row.id))
	return ids

func finish()->void:
	set_walk(false)
	game.queue_free();await ticks(4)
	print("OROM_CHASHMASOR_SHEEP_YARD_"+("OK" if failures==0 else "FAIL")+" "+str({"checks":tests,"failures":failures}))
	quit(0 if failures==0 else 1)

func run()->void:
	root.size=Vector2i(1280,720);Engine.max_fps=0
	game=Main.instantiate();game.inspection=true;root.add_child(game)
	game.frame_sampling_active=false
	game.player.enabled=false;game.player.set_physics_process(false)
	game.player.first_person=true;game.player.position=START;game.player.reset_motion()
	game._update_rural_observers()
	var world:Node3D=game.rural_world
	var cap:=Time.get_ticks_msec()+34000
	while Time.get_ticks_msec()<cap:
		await process_frame
		if world.sites.has(Pen.SITE) and world.is_ground_ready(Pen.CENTRE):break
	if not check("real Chashmasor Main village and terrain collision prepared",world.sites.has(Pen.SITE) and world.is_ground_ready(Pen.CENTRE)):
		await finish();return
	var earlier_goats:Array=goats()
	var earlier_homes: Array=[]
	for one:Dictionary in world.sites[Pen.SITE].homes:earlier_homes.append(one.id)
	var pen:=Pen.new();game.add_child(pen)
	check("authorized flat footprint and old-side approach are off road and wet controls reject",
		Pen.flat_source(Pen.PAD) and Pen.flat_source(Pen.HOME_FLANK) and Pen.flat_source(Pen.GATE_APPROACH)
		and not Pen.flat_source(Rect2(279,1529,2,2)) and not Pen.flat_source(Rect2(422.5,1529,3,2)))
	# A hidden synthetic blocker, not moving or disabling any real old asset.
	# The empty QA node must acquire no model or gate before the native query.
	var hidden:=StaticBody3D.new()
	hidden.position=Pen.CENTRE+Vector3.UP*.50
	hidden.collision_layer=1
	var ghost:=CollisionShape3D.new();var cube:=BoxShape3D.new();cube.size=Vector3(.55,.76,.55);ghost.shape=cube
	hidden.add_child(ghost);game.add_child(hidden)
	await ticks(3)
	check("hidden old-layer body causes fail-closed placement with zero fixture geometry",
		not pen.place_once(world,game.player) and pen.layout==null and pen.gate==null and pen.refusal=="native_envelope_occupied_or_floor_missing",pen.refusal)
	hidden.queue_free()
	await ticks(4)
	if not check("native whole-volume and floor checks then permit actual empty shed and house match",pen.place_once(world,game.player),pen.refusal):
		await finish();return
	await ticks(4)
	check("exact plan marker and functional geometry stay within one bounded empty site",
		earlier_homes.has(Pen.HOME) and pen.layout.get_meta("planned_household")==Pen.FAMILY
		and pen.layout.get_meta("plan_source_id")==Pen.PLAN and Pen.PLAN_CAPACITY==4 and Pen.DESIGN_GROUP_COUNT==3
		and pen.layout.find_children("*","MeshInstance3D",true,false).size()<=10 and pen.feeds.size()==3)
	var cover:=pen.layout.to_global(Vector3(0,0,1.51))
	var open:=pen.layout.to_global(Vector3(0,0,-2.54))
	check("real covered shelter, walkable firm floor, and open unroofed day yard",
		pen.shade_at(cover+Vector3.UP*.6)
		and hit(pen.layout,cover+Vector3.UP*3.65,cover+Vector3.UP*1.65,1)
		and hit(pen.layout,cover+Vector3.UP*.51,cover-Vector3.UP*.02,1)
		and not pen.shade_at(open+Vector3.UP*.65)
		and not hit(pen.layout,open+Vector3.UP*3.12,open+Vector3.UP*1.23,1))
	var closed_from:=Vector3(304.32,92.67,1530.0)
	var closed_to:=Vector3(305.91,92.67,1530.0)
	check("closed gate and static side fence actually obstruct physical probes",
		hit(pen.layout,closed_from,closed_to,16)
		and hit(pen.layout,Vector3(307.4,92.71,1525.92),Vector3(307.4,92.71,1527.07),1))
	var at_start:=pen.stock_snapshot()
	var stranger:=CharacterBody3D.new()
	check("unapproved player, invalid action and out-of-reach player cannot consume demo stock",
		not pen.move_unit(0,stranger,Pen.ROW_LABELS[0])
		and not pen.move_unit(0,game.player,Pen.ROW_LABELS[1])
		and not pen.move_unit(0,game.player,Pen.ROW_LABELS[0]) and pen.stock_snapshot()==at_start)
	stranger.free()
	game.player.enabled=true;game.player.set_physics_process(true);await ticks(12)
	if not check("ordinary old home-side approach reaches the outside gate",
		await walk(Vector3(298.2,92.0,1518.10)) and await walk(Vector3(298.2,92.0,1530.0))
		and await walk(Vector3(303.78,92.0,1530.0)),game.player.global_position):
		await finish();return
	await look(pen.gate)
	var opened:bool=game.interaction.target==pen.gate and game.interaction.execute(&"door_open")
	await ticks(42)
	if not check("ordinary door action opens the real hinged gate",opened and pen.gate.progress>.99
		and not hit(pen.layout,closed_from,closed_to,16),game.interaction.target):
		await finish();return
	check("walk normal threshold; protected closure is rejected on an occupied sweep",
		await walk(Vector3(305.73,92.0,1530.0)) and pen.gate.sweep_occupied()
		and not pen.gate.use(game.player,&"door_close") and pen.gate.requested_open)
	if not check("actual outside water station works through normal context and conserves tokens",
		await walk(Vector3(308.05,92.0,1528.84)) and await transfer(pen.feeds[1],Pen.ROW_LABELS[1])
		and pen.stock_snapshot()=={"feed":4,"water":5,"demonstrator":[0,1,0]}):
		await finish();return
	if not check("use dry pad without jumps; normal covered feed and second water action work",
		await walk(Vector3(309.48,92.0,1530.0)) and await walk(Vector3(311.12,92.06,1530.0))
		and await transfer(pen.feeds[0],Pen.ROW_LABELS[0]) and await transfer(pen.feeds[2],Pen.ROW_LABELS[2])
		and pen.stock_snapshot()=={"feed":3,"water":4,"demonstrator":[1,1,1]}):
		await finish();return
	check("finite feed space fills, then another transfer is denied with conservation",
		await transfer(pen.feeds[0],Pen.ROW_LABELS[0]) and not pen.feeds[0].use(game.player,Pen.ROW_LABELS[0])
		and pen.stock_snapshot()=={"feed":2,"water":4,"demonstrator":[2,1,1]})
	if check("unobstructed ordinary exit through the same front gate",
		await walk(Vector3(309.5,92.0,1530.0)) and await walk(Vector3(307.20,92.0,1530.0))
		and await walk(Vector3(303.77,92.0,1530.0))):
		await look(pen.gate)
		var closed:bool=game.interaction.target==pen.gate and game.interaction.execute(&"door_close")
		await ticks(42)
		check("normal clear closing restores the physical gate and takes no animal action",
			closed and pen.gate.progress<.01 and hit(pen.layout,closed_from,closed_to,16))
	var after_homes: Array=[]
	for one:Dictionary in world.sites[Pen.SITE].homes:after_homes.append(one.id)
	check("continuous movement; old linked homes and four existing pasture IDs unchanged",
		steps>550 and longest<.18 and after_homes==earlier_homes and earlier_goats.size()==4 and goats()==earlier_goats,
		{"motion_ticks":steps,"largest_step_m":longest,"pasture_ids":earlier_goats})
	await finish()

func transfer(node:Node3D,kind:StringName)->bool:
	await look(node)
	return game.interaction.target==node and game.interaction.execute(kind)
