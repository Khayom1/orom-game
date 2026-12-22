extends "res://qa/yozgand_sidearm_touch_test.gd"
## Native stock district, real collision and gameplay input after deterministic
## staging. Animated wade presentation is not an Android performance result.
var actor:CharacterBody3D
var drain:Node3D
var wet_steps:Array[Vector3]=[]
func ticks(n:int)->void:
	for i in n:await physics_frame

func walk(down:bool)->void:
	var e:=InputEventKey.new()
	e.keycode=KEY_S;e.physical_keycode=KEY_S;e.pressed=down
	Input.parse_input_event(e);Input.flush_buffered_events()

func floor_at(p:Vector2)->Vector3:
	return Vector3(p.x,s.world.visit_floor_at(p.x,p.y),p.y)

func place(at_pos:Vector3,direction:Vector2)->void:
	actor.reset_motion()
	actor.global_position=at_pos+Vector3.UP*.20
	actor.last_safe_position=actor.global_position
	actor.yaw=atan2(direction.x,direction.y)
	s.world.set_visit_focus(at_pos)
	await ticks(40)

func input_traverse(start:Vector2, direction:Vector2, limit_m:float)->Dictionary:
	await place(floor_at(start),direction)
	var dry_start:bool=actor.is_on_floor() and not actor.in_water
	var seen_water:=0;var deep:=false;var grounded:=true;var phase_changes:=0
	var max_y_delta:=0.;var max_depth:=0.;var previous_y:=actor.global_position.y
	var before:=false;var original_wet_steps:=wet_steps.size()
	walk(true)
	for i in 220:
		await ticks(1)
		grounded=grounded and actor.is_on_floor()
		deep=deep or actor.swimming
		if actor.in_water:
			seen_water+=1
			max_depth=maxf(max_depth,actor.swim_motion.depth)
		if before!=actor.in_water:phase_changes+=1;before=actor.in_water
		max_y_delta=maxf(max_y_delta,absf(actor.global_position.y-previous_y))
		previous_y=actor.global_position.y
		var p:=Vector2(actor.global_position.x,actor.global_position.z)
		if (p-start).dot(direction)>=limit_m:break
	walk(false);await ticks(25)
	var last:=Vector2(actor.global_position.x,actor.global_position.z)
	return {"started_dry":dry_start,"wade_frames":seen_water,"went_swimming":deep,"always_supported":grounded,
		"changes":phase_changes,"end_dry":not actor.in_water and actor.is_on_floor(),"distance_m":(last-start).dot(direction),
		"max_y_delta_m":max_y_delta,"depth_m":max_depth,"step_splashes":wet_steps.size()-original_wet_steps}

func roof(over:Vector3)->StaticBody3D:
	var a:=StaticBody3D.new()
	a.position=over+Vector3.UP
	var hull:=CollisionShape3D.new();var box:=BoxShape3D.new()
	box.size=Vector3(2.,.30,2.);hull.shape=box
	a.add_child(hull);s.world.add_child(a)
	return a

func run()->void:
	if FileAccess.file_exists("user://district-start.cfg"):quit(2);return
	root.size=Vector2i(1280,720);change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(5);game=current_scene
	if not check(await title_button("SoloButton") and await mount(),"stock Solo title touch mounts real district"):await finish();return
	actor=s.visitor;drain=s.world.get_node("DocumentedWaterPoints")
	actor.stepped.connect(func(p:Vector3,kind:StringName,_power:float):if kind==&"water":wet_steps.append(p))
	var art:=drain.get_node_or_null("IllustrativeChorsuShallows") as MeshInstance3D
	if not check(is_instance_valid(art) and art.is_visible_in_tree() and art.mesh.get_surface_count()==1,"Solo renders one bounded shallow strip"):await finish();return
	check(int(s.world.hydro_count.colliders_added)==0 and int(s.world.hydro_count.shallow_triangles)<=24,"shallow strip adds no collision and at most 24 tris")
	var visible_faces:PackedVector3Array=art.mesh.get_faces()
	var agreement:=true
	for i in range(0,visible_faces.size(),3):
		var p:Vector3=(visible_faces[i]+visible_faces[i+1]+visible_faces[i+2])/3.
		agreement=agreement and absf(actor.water_surface_at(p.x,p.z)-p.y)<.001
	check(agreement,"render and gameplay height match on real water-facing triangles")
	var data:Array=drain.placements
	var coords:Array=data[0].coordinates
	var a:=Vector2(coords[1][0],coords[1][1])
	var b:=Vector2(coords[2][0],coords[2][1])
	var run_dir:=(b-a).normalized();var cross:=Vector2(-run_dir.y,run_dir.x)
	var long_run:=await input_traverse(a.lerp(b,.54),run_dir,4.9)
	print("WADING native longitudinal ",long_run)
	check(long_run.started_dry and long_run.wade_frames>=55 and long_run.end_dry and long_run.changes==2,"dry-to-wade-to-dry transitions via normal input")
	check(long_run.depth_m>=.09 and long_run.depth_m<.15 and not long_run.went_swimming and long_run.always_supported,"ankle-deep, walkable contact without swimming")
	check(long_run.step_splashes>=1 and wet_steps.all(func(p:Vector3)->bool:
		return actor.water_surface_at(p.x,p.z)>p.y+.08),"actual foot contact emits only supported shallow-water splash")
	var across1:=await input_traverse(b-cross*.94,cross,1.88)
	var across2:=await input_traverse(b+cross*.94,-cross,1.88)
	print("WADING native cross sides ",across1," ",across2)
	for row in [across1,across2]:
		check(row.started_dry and row.wade_frames>1 and row.changes==2 and row.end_dry and row.distance_m>1.75 and row.always_supported and not row.went_swimming and row.max_y_delta_m<.08,"either bank can be crossed and left, no teleport or stuck support")
	var road:Vector3=s.world.corridor.point_at(4288.)
	var other:Array=data[1].coordinates
	var west_end:=Vector2(other[-1][0],other[-1][1])
	check(not is_finite(actor.water_surface_at(road.x,road.z)) and not is_finite(actor.water_surface_at(west_end.x,west_end.y)) and not is_finite(actor.water_surface_at(a.x,a.y)),"road, dry field and original damp end have no water volume")
	var platform:=roof(floor_at(b))
	await place(platform.position+Vector3.UP*.15,cross)
	check(actor.is_on_floor() and not actor.in_water and not actor.swimming and is_finite(actor.water_surface_at(b.x,b.y)),"deck above same X/Z remains dry from actual support")
	print("SOLO_SHALLOWS ",checks-failures,"/",checks)
	await finish()
