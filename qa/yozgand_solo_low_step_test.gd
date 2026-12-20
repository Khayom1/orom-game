extends "res://qa/yozgand_solo_walk_recovery_test.gd"
## Genuine foyer #121, two original walking approaches. The two deliberately
## added obstacles are separate negative safety fixtures, not the repaired site.
var home:Node3D
const APPROACH_Z:=8.90
const TOP_Z:=6.48

func sample_floor(local:Vector3)->Dictionary:
	var p:=home.to_global(local)
	var ray:=PhysicsRayQueryParameters3D.create(p+Vector3.UP*.5,p-Vector3.UP*.5,1,[actor.get_rid()])
	return actor.get_world_3d().direct_space_state.intersect_ray(ray)

func walk_through(x:float,from_z:float,to_z:float,stage:=true)->Dictionary:
	if stage:await place(home.to_global(Vector3(x,.22,from_z)))
	var from:=actor.global_position
	var to:=home.to_global(Vector3(x,.1,to_z))
	var heading:=Vector2(to.x-from.x,to.z-from.z).normalized()
	actor.yaw=atan2(-heading.x,-heading.y)
	var old:=from
	var max_y:=0.;var max_xz:=0.;var grounded:=0;var frames_used:=0;var peak_recovery:=0.
	var jumps: int=actor.jump_count
	move_key(KEY_W,true)
	for i in 180:
		await physics_frame
		frames_used+=1
		var b:=actor.global_position
		var diff:=b-old
		max_y=maxf(max_y,absf(diff.y))
		max_xz=maxf(max_xz,diff.slide(Vector3.UP).length())
		peak_recovery=maxf(peak_recovery,actor.landing_recovery)
		grounded+=int(actor.is_on_floor())
		old=b
		if Vector2(b.x-to.x,b.z-to.z).length()<=.135:break
	move_key(KEY_W,false);await ticks(5)
	var answer:=home.to_local(actor.global_position)
	return {"x":answer.x,"y":answer.y,"z":answer.z,"dxz":max_xz,"dy":max_y,
		"jumped":actor.jump_count!=jumps,"recovery":peak_recovery,"grounded":grounded,"ticks":frames_used}

func test_obstacle(at:Vector3,size:Vector3)->StaticBody3D:
	var body:=StaticBody3D.new()
	var collision:=CollisionShape3D.new()
	var box:=BoxShape3D.new();box.size=size;collision.shape=box
	body.add_child(collision);home.add_child(body);body.position=at
	return body

func run()->void:
	if FileAccess.file_exists("user://district-start.cfg"):quit(2);return
	root.size=Vector2i(1280,720)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"));await frames(5);game=current_scene
	if not check(await title_button("SoloButton") and await mount(),"normal stock title to Solo"):await finish();return
	actor=s.visitor
	home=s.world.family_layer.houses.get(121)
	if not check(is_instance_valid(home),"real #121 house and porch"):await finish();return
	await place(home.to_global(Vector3(1.35,.22,APPROACH_Z)))
	var yard:=sample_floor(Vector3(1.35,.16,8.02))
	var top:=sample_floor(Vector3(1.35,.16,6.84))
	var rise:float=top.position.y-yard.position.y if not top.is_empty() and not yard.is_empty() else -1.
	check(absf(rise-.14)<.012 and actor.is_on_floor(),"native colliders have a low, unaltered 14 cm porch and supported approach")
	var centre:=await walk_through(0.,APPROACH_Z,TOP_Z)
	check(centre.z<6.66 and centre.y>.128 and not centre.jumped,"original centre approach still walks up")
	var side:=await walk_through(1.35,APPROACH_Z,TOP_Z)
	print("SOLO_STEP_NATIVE rise_m=",rise," centre=",centre," side=",side)
	check(side.z<6.66 and side.y>.128 and absf(side.x-1.35)<.04 and not side.jumped,
		"plain walking now crosses the low side threshold on its unchanged path")
	check(side.dxz<.078 and side.dy<.197 and side.grounded>=side.ticks-4 and side.recovery==0. and not side.jumped,
		"step stays supported and within bounded movement; no forced jump or fall penalty")
	var down:=await walk_through(1.35,TOP_Z,APPROACH_Z,false)
	check(down.z>8.70 and absf(down.y)<.02 and not down.jumped and down.recovery==0.,
		"ordinary stock descent from the same porch reaches the yard safely")
	var ceiling:=test_obstacle(Vector3(1.35,1.825,7.12),Vector3(1.50,.08,2.20))
	await ticks(2)
	var under:=await walk_through(1.35,APPROACH_Z,TOP_Z)
	print("SOLO_STEP_NEGATIVE overhead=",under)
	check(under.z>7.22 and absf(under.y)<.022,"low-headroom case correctly blocks step-up without passing through the ceiling")
	ceiling.free();await ticks(2)
	var wall:=test_obstacle(Vector3(1.35,.26,7.95),Vector3(1.35,.53,.32))
	await ticks(2)
	var tall:=await walk_through(1.35,APPROACH_Z,TOP_Z)
	print("SOLO_STEP_NEGATIVE tall=",tall)
	check(tall.z>8.10 and absf(tall.y)<.022,"too-high solid stays a wall, not a free vault")
	wall.free();await ticks(2)
	print("SOLO_LOW_STEP ",checks-failures,"/",checks)
	await finish()
