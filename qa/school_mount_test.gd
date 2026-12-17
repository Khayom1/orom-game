extends SceneTree
const School = preload("res://assets/school/school_site.gd")
var site: Node3D
var floor_body: StaticBody3D
var body: CharacterBody3D
var checks: Dictionary = {}
var fail: Array = []

func _initialize() -> void:
	_run.call_deferred()

func check(label: String, result: bool, reading: Variant = null) -> void:
	checks[label] = {"pass":result, "reading": reading}
	if not result:
		fail.append(label)
		printerr("FAILED ", label, ": ", reading)

func at(x: float, y: float, z: float) -> Vector3:
	return site.to_global(Vector3(x,y,z))

func _floor_plate() -> void:
	floor_body = StaticBody3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(60, .5, 60)
	var support := CollisionShape3D.new()
	support.shape = shape
	floor_body.add_child(support)
	root.add_child(floor_body)
	floor_body.global_position = at(0, -.25, 0)

func _actor() -> void:
	body = CharacterBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 1 | 4 | 16
	body.floor_snap_length = .4
	body.floor_max_angle = deg_to_rad(48)
	body.floor_constant_speed = true
	body.floor_stop_on_slope = true
	var standing := CapsuleShape3D.new()
	standing.radius = .29
	standing.height = 1.74
	var collision := CollisionShape3D.new()
	collision.shape = standing
	collision.position.y = .87
	body.add_child(collision)
	root.add_child(body)

func walk(start: Vector3, motion: Vector3, ticks: int) -> Vector3:
	body.global_position = site.to_global(start)
	var flow := site.global_basis * motion
	for i in ticks:
		await physics_frame
		body.velocity = flow + Vector3.DOWN * .50
		body.move_and_slide()
	return site.to_local(body.global_position)

func _run() -> void:
	site = School.new()
	site.name = "School"
	site.position = Vector3(251,92,1530)
	site.rotation.y = PI * .5
	root.add_child(site)
	_floor_plate()
	_actor()
	await physics_frame
	await physics_frame
	check("initial_far", site.get_node_or_null("SchoolNear")==null and site.get_node("SchoolFar").visible)
	check("entry_floor", absf(site.floor_height_at(at(0,1,4.35))-92.14)<.0001)
	check("buried_step_hands_off_to_terrain", absf(site.floor_height_at(at(0,0,6.30))-92.0)<.001)
	check("inside_floor", absf(site.floor_height_at(at(2,0,-1))-92.14)<.0001)
	check("no_spurious_floor", site.floor_height_at(at(0,0,7))==-INF)
	check("dry_head", site.under_roof(at(0,1.76,0)))
	check("dry_porch", site.under_roof(at(0,1.76,5.7)))
	check("rain_at_road", not site.under_roof(at(0,1.76,8)))
	check("rain_above", not site.under_roof(at(0,5.7,0)))
	check("layer", site.get_node("SchoolCollision").collision_layer==1 and site.get_node("SchoolCollision").collision_mask==0)
	check("proxies", site.get_node("SchoolCollision").get_child_count()>=35,site.get_node("SchoolCollision").get_child_count())
	site.update_for_observer(at(0,1,39))
	check("far_no_early_switch",site.get_node_or_null("SchoolNear")==null)
	site.update_for_observer(at(0,1,37.90))
	for i in 2000:
		if site.get_node_or_null("SchoolNear")!=null:break
		await process_frame
	check("near_loaded",site.get_node_or_null("SchoolNear")!=null and not site.get_node("SchoolFar").visible)
	check("batched_desks",site.get_node("SchoolNear").find_children("*","MultiMeshInstance3D",true,false).size()==4)
	site.update_for_observer(at(0,1,42))
	check("hysteresis",site.get_node_or_null("SchoolNear")!=null and not site.get_node("SchoolFar").visible)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.global_position=at(0,2,15)
	site.set_camera_sources([cam])
	site.update_for_observer(at(0,1,60))
	check("camera_keeps_near",not site.get_node("SchoolFar").visible)
	cam.queue_free()
	await process_frame
	await process_frame
	site.update_for_observer(at(0,1,60))
	await process_frame
	await process_frame
	check("camera_can_be_freed",site.get_node_or_null("SchoolNear")==null and site.get_node("SchoolFar").visible)
	var p := await walk(Vector3(0,.012,8),Vector3(0,0,-2.35),200)
	check("walk_through_door_far", p.z<.41 and absf(p.y-.14)<.005,str(p))
	site.update_for_observer(at(0,1,0))
	var p2:=await walk(Vector3(0,.142,0),Vector3(0,0,2.35),205)
	check("walk_out_near", p2.z>7.85 and absf(p2.y)<.005,str(p2))
	var p3:=await walk(Vector3(0,.142,0),Vector3(0,0,-2.35),135)
	check("back_wall",p3.z>-3.45 and p3.z<-3.32,str(p3))
	var p4:=await walk(Vector3(0,.142,0),Vector3(2.35,0,0),50)
	check("desk",p4.x<.72 and p4.x>.51,str(p4))
	var p5:=await walk(Vector3(2,.005,6.2),Vector3(0,0,-2.35),100)
	check("front_wall",p5.z>4.24 and p5.z<4.35,str(p5))
	var p6:=await walk(Vector3(0,.142,1.08),Vector3(2.35,0,0),210)
	check("walk_row_to_teaching_wall",p6.x>6.2 and p6.x<6.5,str(p6))
	for speed in [2.35,4.7]:
		for offset in [-.48,0.0,.48]:
			var pp:=await walk(Vector3(offset,.006,7.2),Vector3(0,0,-speed),int(6.7/speed*60))
			check("entry_%s_%s"%[speed,offset], pp.z < .8 and absf(pp.y-.14)<.005,str(pp))
	var state := site.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(at(0,-.42,0),at(0,1,0),1)
	q.exclude = [floor_body.get_rid(),body.get_rid()]
	var hit := state.intersect_ray(q)
	check("foundation_solid_from_underneath",not hit.is_empty() and hit["collider"]==site.get_node("SchoolCollision"),str(hit.get("position",Vector3.INF)))
	var summary := {"checks":checks,"failed":fail,"count":checks.size()}
	print(JSON.stringify(summary))
	body.free()
	site.free()
	floor_body.free()
	await process_frame
	quit(0 if fail.is_empty() else 1)
