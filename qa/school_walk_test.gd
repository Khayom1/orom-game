extends SceneTree
const Rural:=preload("res://game/rural_layout.gd")
class Stick:
	extends Control
	var vec:=Vector2.ZERO
	func movement()->Vector2:return vec
	func consume_look()->Vector2:return Vector2.ZERO
	func running()->bool:return false
	func travel_speed(walk:float,_run:float)->float:return walk*vec.length()
	func reset_input()->void:vec=Vector2.ZERO

func _initialize()->void:
	test.call_deferred()

func test()->void:
	var scene:=Node3D.new()
	root.add_child(scene)
	var stick:=Stick.new()
	scene.add_child(stick)
	var player=preload("res://game/player.gd").new()
	player.controls=stick
	player.enabled=false
	player.position=Vector3(268.0,92.03,1530.0)
	player.last_safe_position=player.position
	scene.add_child(player)
	var terrain=preload("res://game/world_stream.gd").new()
	scene.add_child(terrain)
	terrain.configure(null)
	var rural=preload("res://game/rural_world.gd").new()
	scene.add_child(rural)
	rural.setup(player,preload("res://game/climate.gd").new(),terrain)
	player.terrain_ready=rural.is_ground_ready
	player.terrain_height=rural.ground_height
	player.water_bed_height=Rural.height
	player.water_height=Rural.water_height
	var obs:Array[Vector3]=[player.global_position]
	rural.set_observers(obs)
	var start:=Time.get_ticks_msec()
	var ready:=false
	while Time.get_ticks_msec()-start<15000:
		await process_frame
		if is_instance_valid(rural.school) and rural.is_ground_ready(Vector3(251,92,1530)) and rural.is_ground_ready(Vector3(268,92,1530)) and rural.school.get_node_or_null("SchoolNear")!=null:
			ready=true
			break
	if not ready:
		print("WALK_FAIL_NOT_READY")
		quit(2)
		return
	print("LOADED ",rural.school.global_position," yaw ",rural.school.global_rotation_degrees.y," time ",Time.get_ticks_msec()-start)
	player.enabled=true
	for i in 12: await physics_frame
	var report:Dictionary={"start":str(player.position),"airborne":0,"dry":true,"max_y_delta":0.0,"ground_delta":0.0,"outside_roof":rural.under_roof(player.position+Vector3.UP*.8),"steps":0}
	for leg in [0,1]:
		var pos:Vector3=player.position
		stick.vec=Vector2.LEFT if leg==0 else Vector2.RIGHT
		for i in 750:
			await physics_frame
			if not player.is_on_floor(): report.airborne+=1
			if player.in_water: report.dry=false
			report.steps+=1
			report.max_y_delta=maxf(report.max_y_delta,absf(player.position.y-pos.y))
			report.ground_delta=maxf(report.ground_delta,absf(player.position.y-rural.ground_height(player.position.x,player.position.z)))
			pos=player.position
			if (leg==0 and pos.x<251.15) or (leg==1 and pos.x>267.45): break
		stick.vec=Vector2.ZERO
		for i in 16: await physics_frame
		if leg==0:
			report.inside=str(player.position)
			report.inside_ok=absf(player.position.x-251.0)<.7 and absf(player.position.y-92.14)<.02
			report.inside_roof=rural.under_roof(player.position+Vector3.UP*.8)
		else:
			report.exit=str(player.position)
			report.exit_ok=absf(player.position.x-268)<1 and absf(player.position.y-92.0)<.02
			report.exit_roof=rural.under_roof(player.position+Vector3.UP*.8)
	report.jump_count=player.jump_count
	print("WALK_RESULT/",JSON.stringify(report))
	terrain.shutdown()
	scene.queue_free()
	await process_frame
	await process_frame
	quit(0 if report.inside_ok and report.exit_ok and report.inside_roof and not report.exit_roof and not report.outside_roof and report.jump_count==0 and report.airborne==0 and report.dry else 1)
