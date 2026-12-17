extends SceneTree
## Native OROM Player, 60 Hz, identical flat-grade placement to the south shopping street.
const Site = preload("res://assets/storefronts/storefront_site.gd")
const Player = preload("res://game/player.gd")
class Stick:
	extends Control
	var vec := Vector2.ZERO
	var sprint := false
	func movement() -> Vector2: return vec
	func consume_look() -> Vector2: return Vector2.ZERO
	func running() -> bool: return sprint
	func travel_speed(walk: float, run: float) -> float:
		return (run if sprint else walk) * vec.length()

var site: Node3D
var stick := Stick.new()
var actor: CharacterBody3D
var checks := 0
var failed := 0
var ticks := 0
var lost := 0
var walls := 0

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, what: String) -> void:
	checks += 1
	if not condition:
		failed += 1
		printerr(site.name," ",what)

func wait_close(key: String) -> bool:
	for _i in 2000:
		if site.get_node_or_null(key + "Near") != null: return true
		await process_frame
	return false

func ground(x: float,z: float) -> float:
	return maxf(92.0,site.floor_height_at(Vector3(x,92,z)))

func walk(offset: float, sprint: bool) -> void:
	actor.position = site.to_global(Vector3(offset,.008,8.5))
	actor.last_safe_position = actor.position
	actor.velocity = Vector3.ZERO
	stick.vec = Vector2.ZERO
	stick.sprint = sprint
	for _i in 8: await physics_frame
	for end: Vector2 in [Vector2(offset,0),Vector2(-2.57,.08),Vector2(2.57,.08),Vector2(offset,.35),Vector2(offset,8.5)]:
		var reached := false
		for _i in 450:
			var local := site.to_local(actor.position)
			var delta := end - Vector2(local.x,local.z)
			var speed := Player.RUN_SPEED if sprint else Player.WALK_SPEED
			stick.vec = delta.normalized() * clampf((sqrt(28.0 * delta.length())-.23)/speed,0,1)
			if delta.length() < .022 and actor.velocity.length() < .40:
				reached = true
				stick.vec = Vector2.ZERO
				break
			await physics_frame
			ticks += 1
			if not actor.is_on_floor(): lost += 1
			if actor.is_on_wall(): walls += 1
		check(reached,"reach %s on x=%s from %s" % [end,offset,site.to_local(actor.position)])
		if not reached: break
	stick.vec = Vector2.ZERO
	for _i in 8: await physics_frame
	check(not site.under_roof(actor.position) and actor.jump_count == 0, "outside without jump")

func block(start: Vector3, motion: Vector2, expected: float, xaxis: bool = false) -> void:
	stick.vec = Vector2.ZERO
	actor.position = site.to_global(start)
	actor.last_safe_position = actor.position
	actor.velocity = Vector3.ZERO
	for _i in 7: await physics_frame
	stick.vec = motion
	stick.sprint = true
	for _i in 70: await physics_frame
	var pos := site.to_local(actor.position)
	check(absf((pos.x if xaxis else pos.z)-expected)<.045, "blocked at %s with %s" % [expected,pos])
	stick.vec = Vector2.ZERO

func run() -> void:
	var floor_body := StaticBody3D.new()
	var slab := BoxShape3D.new()
	slab.size = Vector3(84,.40,44)
	var shape := CollisionShape3D.new()
	shape.shape = slab
	floor_body.add_child(shape)
	floor_body.position = Vector3(280,91.8,1491.5)
	root.add_child(floor_body)
	root.add_child(stick)
	for kind in ["grocery","pharmacy"]:
		var key: String = kind.capitalize()
		site = Site.new(kind)
		site.position = Vector3(295.0 if kind == "grocery" else 269.75,92,1491.5)
		site.rotation.y = PI
		root.add_child(site)
		var body := site.get_node(key+"Collision") as StaticBody3D
		var far := site.get_node(key+"Far") as Node3D
		check(far.visible and site.get_node_or_null(key+"Near")==null,"initial shell")
		site.update_for_observer(site.to_global(Vector3(0,0,33.01)))
		check(far.visible,"stays on far shell outside threshold")
		site.update_for_observer(site.to_global(Vector3(0,0,32.99)))
		check(await wait_close(key) and not far.visible,"near loaded at 33 m")
		site.update_for_observer(site.to_global(Vector3(0,0,41.99)))
		check(not far.visible,"near retained in hysteresis")
		var far_cam := Camera3D.new()
		far_cam.position = site.to_global(Vector3(0,1.7,64))
		root.add_child(far_cam)
		var phone := Camera3D.new()
		phone.position = site.to_global(Vector3(0,1.7,12))
		root.add_child(phone)
		far_cam.current = true
		site.set_camera_sources([phone])
		site.update_for_observer(site.to_global(Vector3(0,0,43)))
		check(not far.visible,"phone camera")
		phone.free()
		site.update_for_observer(site.to_global(Vector3(0,0,43)))
		await process_frame
		check(far.visible and body==site.get_node(key+"Collision"),"far recovery and collision")
		far_cam.free()
		site.update_for_observer(site.position)
		check(await wait_close(key) and not far.visible,"return")
		check(site.under_roof(site.to_global(Vector3(0,1.74,0))),"indoors")
		check(not site.under_roof(site.to_global(Vector3(0,1.74,3.7))),"toe open")
		check(not site.under_roof(site.to_global(Vector3(0,5,0))),"above roof")
		for z in [3.48,2.85,1.7,0.]:
			for x in [-.62,0.,.62]:
				var p := site.to_global(Vector3(x,Site.FLOOR_Y,z))
				var ray := PhysicsRayQueryParameters3D.create(p+Vector3.UP*.5,p+Vector3.DOWN*.5,1)
				var hit := site.get_world_3d().direct_space_state.intersect_ray(ray)
				check(not hit.is_empty() and absf(hit.position.y-site.floor_height_at(p))<.001,"floor ray %s" % p)
		actor = Player.new()
		actor.controls = stick
		actor.terrain_height = ground
		actor.yaw = PI
		actor.position = site.to_global(Vector3(0,.01,8.5))
		actor.last_safe_position = actor.position
		root.add_child(actor)
		for sprint in [false,true]:
			for x in [-.62,0.,.62]: await walk(x,sprint)
		await block(Vector3(0,.03,1.2),Vector2.UP,-.59)
		for side in [-1.,1.]:
			await block(Vector3(side*2,.03,5),Vector2.UP,3.14)
			await block(Vector3(side*3.46,.03,5.5),Vector2.UP,3.705)
			await block(Vector3(side*1.2,.03,.25),Vector2(side,0),2.89*side,true)
		actor.free()
		site.free()
		await process_frame
	print("Storefront checks=",checks," failed=",failed," stock_ticks=",ticks," airborne=",lost," walls=",walls)
	quit(0 if failed==0 and lost==0 and walls==0 else 1)
