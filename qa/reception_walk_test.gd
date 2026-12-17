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
	player.position=Vector3(292.0,92.03,1530.0)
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
		if is_instance_valid(rural.school) and is_instance_valid(rural.public_reception) and rural.is_ground_ready(Vector3(309,92,1530)) and rural.is_ground_ready(Vector3(292,92,1530)) and rural.public_reception.get_node_or_null("ReceptionNear")!=null:
			ready=true
			break
	if not ready:
		print("WALK_FAIL_NOT_READY")
		quit(2)
		return
	print("LOADED ",rural.public_reception.global_position," yaw ",rural.public_reception.global_rotation_degrees.y," time ",Time.get_ticks_msec()-start)
	player.enabled=true
	for i in 12: await physics_frame
	var report:Dictionary={"start":str(player.position),"airborne":0,"dry":true,"max_y_delta":0.0,"ground_delta":0.0,"outside_roof":rural.under_roof(player.position+Vector3.UP*.8),"steps":0}
	for leg in [0,1]:
		var pos:Vector3=player.position
		stick.vec=Vector2.RIGHT if leg==0 else Vector2.LEFT
		for i in 750:
			await physics_frame
			if not player.is_on_floor(): report.airborne+=1
			if player.in_water: report.dry=false
			report.steps+=1
			report.max_y_delta=maxf(report.max_y_delta,absf(player.position.y-pos.y))
			report.ground_delta=maxf(report.ground_delta,absf(player.position.y-rural.ground_height(player.position.x,player.position.z)))
			pos=player.position
			if (leg==0 and pos.x>307.45) or (leg==1 and pos.x<292.40): break
		stick.vec=Vector2.ZERO
		for i in 16: await physics_frame
		if leg==0:
			report.inside=str(player.position)
			report.inside_ok=absf(player.position.x-307.75)<.8 and absf(player.position.y-92.24)<.02
			report.inside_roof=rural.under_roof(player.position+Vector3.UP*.8)
		else:
			report.exit=str(player.position)
			report.exit_ok=absf(player.position.x-292)<1 and absf(player.position.y-92.0)<.02
			report.exit_roof=rural.under_roof(player.position+Vector3.UP*.8)
	report.jump_count=player.jump_count
	report.school_unchanged=rural.school.global_position.is_equal_approx(Rural.CHASHMASOR_SCHOOL.position)
	report.reception_correct=rural.public_reception.global_position.is_equal_approx(Rural.CHASHMASOR_PUBLIC_RECEPTION.position)
	print("WALK_RESULT/",JSON.stringify(report))
	terrain.shutdown()
	scene.queue_free()
	await process_frame
	await process_frame
	quit(0 if report.inside_ok and report.exit_ok and report.inside_roof and not report.exit_roof and not report.outside_roof and report.school_unchanged and report.reception_correct and report.jump_count==0 and report.airborne==0 and report.dry else 1)
