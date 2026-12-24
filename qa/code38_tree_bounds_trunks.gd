extends SceneTree
## Native baseline-equivalent authored positions, model bounds, and real trunk physics.
## Run headless, no A35 FPS claim. Ultra uses the actual tree portrait tier.
const World=preload("res://game/yozgand/yozgand_real.tscn")
const F=preload("res://assets/yozgand_real/foliage.gd")
const W=preload("res://game/yozgand/solid_landscape.gd")
var checks:=0
var failures:=0
func _initialize()->void:run.call_deferred()
func ck(ok:bool,why:String)->void:
	checks+=1
	if not ok:
		failures+=1
		if failures<25:printerr("TREE38_FAIL ",why)
func overlaps(box:AABB,planes:Array[Plane])->bool:
	for p in planes:
		var n:=box.position
		if p.normal.x<0.:n.x=box.end.x
		if p.normal.y<0.:n.y=box.end.y
		if p.normal.z<0.:n.z=box.end.z
		if p.distance_to(n)>.001:return false
	return true
func tri_count(m:Mesh)->int:
	var n:=0
	for i in m.get_surface_count():
		var c:int=m.surface_get_array_index_len(i)
		n+=int(c/3) if c>0 else int(m.surface_get_array_len(i)/3)
	return n
func physics_frames(n:int)->void:
	for i in n:await physics_frame
func ray_tree(world3d:World3D,at:Vector3,d:Vector3)->bool:
	var q:=PhysicsRayQueryParameters3D.create(at-d,at+d,1)
	var h:=world3d.direct_space_state.intersect_ray(q)
	var node:=h.get("collider") as StaticBody3D
	return is_instance_valid(node) and str(node.name).begins_with("Timber_")
func capsule_hits(world3d:World3D,at:Vector3)->bool:
	var q:=PhysicsShapeQueryParameters3D.new()
	var shape:=CapsuleShape3D.new();shape.radius=.13;shape.height=.4
	q.shape=shape;q.transform.origin=at;q.collision_mask=1
	return world3d.direct_space_state.intersect_shape(q,1).size()>0
func profile_fixture()->void:
	var vp:=SubViewport.new();vp.own_world_3d=true
	vp.render_target_update_mode=SubViewport.UPDATE_DISABLED;root.add_child(vp)
	var wood:=W.new();vp.add_child(wood)
	var fixtures:=[]
	for i in 5:
		var scalev:=.83+.07*i
		var pose:=Transform3D(Basis(Vector3.UP,i*.81).scaled_local(Vector3(scalev,scalev*1.04,scalev)),Vector3(4.+i*5.,2.,4.))
		var kind:=i if i<3 else i-3
		var west:=i>=3
		if west:wood.record_west_tree(pose,kind)
		else:wood.record_tree(pose,kind)
		fixtures.append([pose,kind,west])
	wood.update_focus(Vector3(12.,2.,4.))
	await physics_frames(3)
	ck(wood.stem_count==5 and wood.active.size()==1,"one wood-only cylinder per native profile")
	var body:StaticBody3D=wood.active.values()[0]
	ck(body.get_shape_owners().size()==5,"no additional canopy/branch shapes")
	for id:int in body.get_shape_owners():
		ck(body.shape_owner_get_shape_count(id)==1 and body.shape_owner_get_shape(id,0) is CylinderShape3D,"single compact cylinder")
	for f:Array in fixtures:
		var pose:Transform3D=f[0];var kind:int=f[1];var west:bool=f[2]
		var a:=Vector3(0.,-.19,0.) if west else Vector3(.07,0.,.08)
		var b:=Vector3(.11,2.16,.13) if west else Vector3(.11,W.TREE_FORK_Y[kind],-.05)
		var cap:float=W.WEST_CORE_TOP[kind] if west else W.TREE_CORE_TOP[kind]
		var r:float=W.WEST_CORE_RADIUS[kind] if west else W.TREE_CORE_RADIUS[kind]
		var stem:=pose*a.lerp(b,(.67-a.y)/(b.y-a.y))
		var upper:=pose*a.lerp(b,(cap+.28-a.y)/(b.y-a.y))
		var root_rad:float=[.268,.297][kind] if west else [.20,.31,.22][kind]
		var fork_rad:float=[.15,.185][kind] if west else [.12,.22,.17][kind]
		var bark_inner:=lerpf(root_rad,fork_rad,(cap-a.y)/(b.y-a.y))*cos(PI/7.)
		ck(r<bark_inner,"radius inside conservative tapered bark")
		ck(ray_tree(wood.get_world_3d(),stem,Vector3.RIGHT*.7),"lower trunk real native ray hit")
		ck(not ray_tree(wood.get_world_3d(),upper,Vector3.RIGHT*.7),"upper branch/canopy ray clear")
		ck(not ray_tree(wood.get_world_3d(),stem+Vector3.BACK*.50,Vector3.RIGHT*.7),"air beside bark ray clear")
		ck(capsule_hits(wood.get_world_3d(),stem),"body overlaps physical lower stem")
		ck(not capsule_hits(wood.get_world_3d(),upper+Vector3.UP*.45),"no capsule overlap in canopy")
		ck(not capsule_hits(wood.get_world_3d(),stem+Vector3.BACK*.5),"no invisible collision beside stem")
	vp.queue_free()
	await process_frame
func run()->void:
	await profile_fixture()
	if "--profiles-only" in OS.get_cmdline_user_args():
		print("TREE38_PROFILE_NATIVE ",checks-failures,"/",checks);quit(1 if failures else 0);return
	root.set_meta(&"orom_ultra",true)
	var world:=World.instantiate() as Node3D
	root.add_child(world)
	for i in 1000:
		if world.build_ok:break
		await process_frame
	if not world.build_ok:ck(false,"native world fixture built");quit(1);return
	var foliage:=world.get_node("OrchardsCourtyardsAndTreeLines")
	var groups:=[]
	var counts:={"trees":0,"batches":0,"tightened":0,"expanded":0,"center_equal":0,"old_volume":0.,"new_volume":0.}
	for key:Vector2i in foliage._records:
		var shift:=Vector3(float(key.x)*F.CELL,0.,float(key.y)*F.CELL)
		for k in 3:
			var a:Array=foliage._records[key][k]
			if a.is_empty():continue
			var p:Dictionary=foliage._batch_payload(a,k,shift)
			var old:AABB=p.stock_bounds;var new:AABB=p.draw_bounds
			var base:=Transform3D(Basis.IDENTITY,shift)
			ck(new.encloses(p.occupied.grow(.12)),"all authored near/far/wind geometry remains inside")
			if old.encloses(p.occupied.grow(.12)):
				ck(old.encloses(new) and (base*new).get_center()==(base*old).get_center(),"old LOD center preserved")
			var n:=foliage.get_node("%s_%d_%d_near"%[F.SPECIES[k],key.x,key.y]) as MultiMeshInstance3D
			var f:=foliage.get_node("%s_%d_%d_far"%[F.SPECIES[k],key.x,key.y]) as MultiMeshInstance3D
			ck(n.custom_aabb==new and f.custom_aabb==new and n.visibility_range_end==F.SWITCH and f.visibility_range_begin==F.SWITCH and f.visibility_range_end==F.FAR,"actual near and far share exact range and fitted box")
			ck(n.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_ON and f.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and n.multimesh.instance_count==a.size() and f.multimesh.instance_count==a.size(),"shadow flags, models and counts preserved")
			for i in a.size():
				var t:Transform3D=a[i][0];t.origin-=shift
				ck(t==p.transforms[i],"exact authored pose")
			counts.trees+=a.size();counts.batches+=1
			if old.encloses(new) and old!=new:counts.tightened+=1
			if not old.encloses(new):counts.expanded+=1
			if (base*new).get_center()==(base*old).get_center():counts.center_equal+=1
			counts.old_volume+=old.get_volume();counts.new_volume+=new.get_volume()
			groups.append({"old":base*old,"new":base*new,"near_tri":tri_count(n.multimesh.mesh)*a.size(),"far_tri":tri_count(f.multimesh.mesh)*a.size(),"n":a.size()})
	var cam:=Camera3D.new();root.add_child(cam);cam.make_current();cam.fov=65.;cam.far=5200.
	var old_batches:=0;var new_batches:=0;var old_instances:=0;var new_instances:=0;var old_tris:=0;var new_tris:=0;var probes:=0
	var roadmap:Dictionary=load("res://game/yozgand/yozgand.json").data
	for road in roadmap.roads:
		if road.points.size()<2:continue
		var stride:=maxi(1,road.points.size()/5)
		for i in range(0,road.points.size(),stride):
			var p:Array=road.points[i]
			var y:float=world.height_local(p[0],p[1])
			if not is_finite(y):continue
			cam.position=Vector3(p[0],y+1.7,p[1])
			for j in 8:
				cam.rotation=Vector3(-.06,TAU*j/8.,0.)
				var planes:=cam.get_frustum()
				probes+=1
				for g in groups:
					var a:AABB=g.old;var b:AABB=g.new
					var da:=a.get_center().distance_to(cam.global_position);var db:=b.get_center().distance_to(cam.global_position)
					if da<F.FAR and overlaps(a,planes):
						old_batches+=1;old_instances+=g.n;old_tris+=g.near_tri if da<F.SWITCH else g.far_tri
					if db<F.FAR and overlaps(b,planes):
						new_batches+=1;new_instances+=g.n;new_tris+=g.near_tri if db<F.SWITCH else g.far_tri
	print("TREE38_BOUND_PROOF ",JSON.stringify({"counts":counts,"viewpoints":probes,"old_candidate_batches":old_batches,"new_candidate_batches":new_batches,"old_candidate_instances":old_instances,"new_candidate_instances":new_instances,"old_candidate_triangles":old_tris,"new_candidate_triangles":new_tris}))
	ck(counts.tightened>0 and new_tris<old_tris and new_batches<old_batches,"frustum candidate work reduced on map routes")
	# Traverse active authored trunk registry, native world/contact shapes only.
	world.install_trunk_contacts(false)
	var wood:Node3D=world.solid_landscape
	ck(is_instance_valid(wood) and wood.stem_count>counts.trees,"shared tree-only registry includes neighborhood and orchard")
	var sample_count:=0
	var hit_count:=0
	var clear_count:=0
	var branch_count:=0
	var samples:=[]
	for k in foliage._records:
		for kind in 3:
			var arr:Array=foliage._records[k][kind]
			if arr.is_empty():continue
			samples.append([arr[0][0],kind])
			if samples.size()>=36:break
		if samples.size()>=36:break
	for f:Array in samples:
		var pose:Transform3D=f[0];var kind:int=f[1]
		var base:=Vector3(.07,0.,.08);var fork:=Vector3(.11,W.TREE_FORK_Y[kind],-.05)
		var stem:=pose*base.lerp(fork,.72/fork.y)
		var upper:=pose*base.lerp(fork,(float(W.TREE_CORE_TOP[kind])+.3)/fork.y)
		wood.update_focus(stem);await physics_frames(2)
		sample_count+=1
		if ray_tree(world.get_world_3d(),stem,Vector3.RIGHT*.36):hit_count+=1
		if not ray_tree(world.get_world_3d(),stem+Vector3.BACK*.55,Vector3.RIGHT*.36):clear_count+=1
		if not ray_tree(world.get_world_3d(),upper,Vector3.RIGHT*.36):branch_count+=1
	print("TREE38_ACTUAL_WORLD_TRUNKS ",JSON.stringify({"tested":sample_count,"stem_hits":hit_count,"side_air":clear_count,"high_air":branch_count,"shared_registry":wood.stem_count,"active_cells":wood.active.size()}))
	ck(hit_count==sample_count and clear_count==sample_count and branch_count==sample_count,"native authored tree stems solid, side and upper air clear")
	wood.update_focus(Vector3(110000.,0.,110000.));await physics_frames(2)
	ck(wood.active.is_empty(),"no distant stale blockers")
	print("TREE38_NATIVE ",checks-failures,"/",checks)
	world.queue_free();await process_frame
	quit(1 if failures else 0)
