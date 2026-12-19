extends SceneTree
## Normal menu -> Solo. --standalone-scenery permits mounting only the candidate
## scenery when replaying an unmodified game package; integrated runs forbid it.
var checks:=0
var errors:=0
func _initialize()->void: run.call_deferred()
func need(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		errors+=1
		printerr("CURATED_PROP_FAIL ",label)
func frames(n:int)->void:
	for i in n: await process_frame
func steps(n:int)->void:
	for i in n: await physics_frame
func ray(space:PhysicsDirectSpaceState3D,a:Vector3,b:Vector3)->Dictionary:
	var q:=PhysicsRayQueryParameters3D.create(a,b,0xffffffff)
	return space.intersect_ray(q)
func run()->void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(5)
	var game:=current_scene
	var solo:=game.find_child("SoloButton",true,false) as Button
	need(is_instance_valid(solo) and solo.is_visible_in_tree(),"stock title Solo")
	if not solo:quit(1);return
	solo.pressed.emit()
	for f in 2800:
		await physics_frame
		if is_instance_valid(game.session) and not game._loading and game.session.active() and game.session.fleet.parking_ready:break
	var s:CanvasLayer=game.session
	need(is_instance_valid(s) and not game._loading and s.active(),"stock Solo finishes")
	if not is_instance_valid(s) or not s.active():quit(1);return
	var w:Node3D=s.world
	need(w.build_ok and w.family_layer.houses.size()==20 and s.fleet.cars.size()==4,"whole live world")
	var loose:=w.get_node_or_null("DistrictCuratedProps") as Node3D
	if not loose and "--standalone-scenery" in OS.get_cmdline_user_args():
		loose=load("res://game/yozgand/props/curated_breakables.gd").new()
		loose.name="DistrictCuratedProps"
		w.add_child(loose)
		print("CURATED_PROP_MANUAL_MOUNT subcomponent QA only")
	need(is_instance_valid(loose),"props mounted")
	if not loose:quit(1);return
	await steps(3)
	var yard:=w.get_node("CivicDestinations/waste") as Node3D
	var solids:=yard.get_node("Static").get_child_count()
	var articles:=get_nodes_in_group(&"orom_curated_breakable")
	need(articles.size()==3,"three opt-in objects only")
	need(loose.global_transform.is_equal_approx(yard.global_transform),"follows authored yard")
	var space:=w.get_world_3d().direct_space_state
	var meshes:=0
	var gate_before:=ray(space,yard.to_global(Vector3(-8.,1.,.5)),yard.to_global(Vector3(-8.,-.2,.5)))
	var wall_before:=ray(space,yard.to_global(Vector3(-4.,.42,6.9)),yard.to_global(Vector3(-4.,.42,4.5)))
	need(gate_before.get("collider") is StaticBody3D and absf(yard.to_local(gate_before.position).y)<.04,"gate floor in position")
	need(wall_before.get("collider")==yard.get_node("Static"),"old perimeter stops queries")
	var taken:=[]
	for n:StaticBody3D in articles:
		need(n.get_parent()==loose and n.get("used")==false,"fresh curated prop "+str(n.name))
		var mesh:=n.get_child(0) as MeshInstance3D
		var bounds:=mesh.get_aabb()
		meshes+=int(mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size()/3.)
		var point:=n.to_global(Vector3(0,bounds.size.y*.45,0))
		var toward:=yard.global_basis*Vector3.FORWARD
		var front:=ray(space,point+toward*.50,point)
		need(front.get("collider")==n,"near face reachable "+str(n.name))
		var wall_behind:=ray(space,yard.to_global(Vector3(n.position.x,bounds.size.y*.45,7.)),point)
		need(wall_behind.get("collider")==yard.get_node("Static"),"wall blocks rear ray "+str(n.name))
		var floor:=ray(space,n.to_global(Vector3(.38,.6,0)),n.to_global(Vector3(.38,-.2,0)))
		need(floor.get("collider") is StaticBody3D and not floor.collider.is_in_group(&"orom_curated_breakable") and absf(n.position.y-yard.to_local(floor.position).y)<.012,"actual support within 12 mm at "+str(n.name))
		taken.append(n)
	for n:Node in taken:
		need(n.call("try_break_prop")==true,"first event")
		need(n.call("try_break_prop")==false,"same-tick double event ignored")
		need(n.get("collision_layer")==0 and not n.get("visible"),"instant removal from view and queries")
	need(get_nodes_in_group(&"orom_curated_breakable").is_empty(),"no other articles implicitly assigned")
	await steps(3)
	var total:=0
	var clusters:=0
	var nodes:=loose.get_children()
	for child in nodes:
		if child is MultiMeshInstance3D:
			clusters+=1; total+=child.multimesh.instance_count
			need(child.get_child_count()==0,"visual-only fragment batch")
	need(clusters==3 and total==18,"maximum simultaneous six chips per Article")
	for i in 150:
		if loose.get_child_count()==0:break
		await physics_frame
	need(loose.get_child_count()==0,"all cosmetic debris retired")
	need(yard.get_node("Static").get_child_count()==solids,"yard collision set unchanged")
	var wall_after:=ray(space,yard.to_global(Vector3(-4.,.42,6.9)),yard.to_global(Vector3(-4.,.42,4.5)))
	var gate_after:=ray(space,yard.to_global(Vector3(-8.,1.,.5)),yard.to_global(Vector3(-8.,-.2,.5)))
	need(wall_after.get("collider")==wall_before.get("collider") and gate_before.get("collider")==gate_after.get("collider"),"original wall and gate still respond")
	need(meshes<=1500,"bounded entire set geometry")
	print("CURATED_PROP_STATS meshes 3 triangles ",meshes," shard batches ",clusters," transient visuals ",total," remaining ",loose.get_child_count()," original yard hulls ",solids)
	s._show_options(true)
	game.find_child("ReturnDistrictTitle",true,false).pressed.emit()
	await frames(4)
	need(not is_instance_valid(game.session) and game.menu.visible,"stock exit to menu")
	print("CURATED_PROP ",checks-errors,"/",checks)
	quit(0 if not errors else 1)
