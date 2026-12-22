extends "res://qa/yozgand_sidearm_touch_test.gd"
## Stock title and Panj. One test placement occurs outside the actual storefront;
## the real player walks through the door and jumps onto the authored fixture.
const SEAT_X := -2.427
const SEAT_Z := 2.288
var actor:CharacterBody3D
var site:Node3D
func ticks(n:int)->void:
	for i in n:await physics_frame

func place(at:Vector3)->void:
	actor.reset_motion();actor.global_position=at;actor.last_safe_position=at
	s.world.set_visit_focus(at)
	await ticks(22)

func ray(a:Vector3,b:Vector3)->Dictionary:
	return actor.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(site.to_global(a),site.to_global(b),1,[actor.get_rid()]))

func surface_name(hit:Dictionary)->StringName:
	if hit.is_empty():return &""
	var body:=hit.get("collider") as StaticBody3D
	return body.shape_owner_get_owner(body.shape_find_owner(hit.shape)).name if is_instance_valid(body) else &""

func authored_seat_top(model:Node3D)->float:
	if not is_instance_valid(model):return -INF
	# Triangle check is QA-only. Do not use draw meshes for runtime physics.
	var from:=Vector3(SEAT_X,.75,SEAT_Z)
	var to:=Vector3(SEAT_X,.39,SEAT_Z)
	var height:=-INF
	var shapes:=model.find_children("*","MeshInstance3D",true,false)
	if model is MeshInstance3D:shapes.push_back(model)
	for mesh_node:MeshInstance3D in shapes:
		var mesh:=mesh_node.mesh
		if mesh==null:continue
		var from_mesh:=mesh_node.to_local(site.to_global(from))
		var to_mesh:=mesh_node.to_local(site.to_global(to))
		for surface in mesh.get_surface_count():
			var a:=mesh.surface_get_arrays(surface)
			var vertices:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
			var indices:PackedInt32Array=a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
			var n:=vertices.size() if indices.is_empty() else indices.size()
			for i in range(0,n-2,3):
				var v0:=vertices[i if indices.is_empty() else indices[i]]
				var v1:=vertices[i+1 if indices.is_empty() else indices[i+1]]
				var v2:=vertices[i+2 if indices.is_empty() else indices[i+2]]
				var p:Variant=Geometry3D.segment_intersects_triangle(from_mesh,to_mesh,v0,v1,v2)
				if p is Vector3:height=maxf(height,site.to_local(mesh_node.to_global(p)).y)
	return height

func go(x:float,z:float,limit:int=180)->bool:
	var goal:Vector3=site.to_global(Vector3(x,0,z))
	for i in limit:
		var d:Vector3=(goal-actor.global_position).slide(Vector3.UP)
		if d.length()<.10:
			c.move_vector=Vector2.ZERO
			await ticks(4)
			return true
		actor.yaw=atan2(-d.x,-d.z)
		c.move_vector=Vector2.UP*.77
		await physics_frame
	c.move_vector=Vector2.ZERO
	return false

func run()->void:
	root.size=Vector2i(1280,720)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(5);game=current_scene
	if not check(await title_button("SoloButton") and await mount(),"native title enters Solo"):await finish();return
	actor=s.visitor
	await place(s.world.panj.approach_origin)
	for _i in 140:
		await physics_frame
		if s.world.panj.built:break
	site=s.world.panj.art.pharmacy
	if not check(is_instance_valid(site),"stock Panj pharmacy exists"):await finish();return
	await place(site.to_global(Vector3(0,.08,4.65)))
	check(await go(0,1.08),"ordinary walk on the existing public entrance")
	if not check(await go(SEAT_X,1.10),"ordinary walk reaches front of real waiting seat"):await finish();return
	var down=ray(Vector3(SEAT_X,1.2,SEAT_Z),Vector3(SEAT_X,.17,SEAT_Z))
	var ghost=ray(Vector3(SEAT_X,.75,1.55),Vector3(SEAT_X,.75,2.37))
	var top:float=site.to_local(down.get("position",Vector3.INF)).y
	var model:=site.get_node_or_null("PharmacyNear") as Node3D
	var art_top:=authored_seat_top(model)
	print("PANJ_PHARMACY_BENCH physical_top=",top," mesh_top=",art_top," shape=",surface_name(down)," waist_empty=",ghost.is_empty())
	check(is_finite(art_top) and art_top>=.48 and art_top<=.53,"actual near visual triangles resolve the upholstered seat height")
	check(absf(top-art_top)<.025,"physical support coincides with upholstered waiting seat")
	check(ghost.is_empty(),"empty view above real chest-free seat is not obstructed")
	actor.yaw=atan2(-site.global_basis.z.x,-site.global_basis.z.z)
	c.move_vector=Vector2.UP*.88
	touch(&"jump")
	var highest:float=-INF
	var airborne:=0
	var best_z:float=-INF
	var grounded_at:=-999.
	for _i in 85:
		await physics_frame
		var p:=site.to_local(actor.global_position)
		highest=maxf(highest,p.y)
		best_z=maxf(best_z,p.z)
		if not actor.is_on_floor():airborne+=1
		if p.z>2.13 and p.y>.4:c.move_vector=Vector2.ZERO
		if actor.is_on_floor() and p.z>2.00 and p.y>.45:
			grounded_at=p.y
			c.move_vector=Vector2.ZERO
			break
	c.move_vector=Vector2.ZERO
	print("PANJ_PHARMACY_JUMP top=",highest," max_z=",best_z," airborne=",airborne," end=",site.to_local(actor.global_position)," grounded_at=",grounded_at)
	check(airborne>10 and grounded_at>.48 and grounded_at<.54,"native jump lands and bears body on upholstered seat")
	var back:=ray(Vector3(SEAT_X,.786,2.34),Vector3(SEAT_X,.786,2.76))
	check(str(surface_name(back)).begins_with("BenchBack"),"actual padded back remains solid at its visible place")
	var other:=ray(Vector3(2.39,1.20,2.27),Vector3(2.39,.20,2.27))
	check(surface_name(other)==&"DisplayR","opposite pharmacy display stays unchanged")
	await go(SEAT_X,1.10)
	check(await go(0,1.08) and await go(0,4.65),"native actor can leave through the original doorway")
	var carrier:RID=down.get("rid",RID())
	await place(s.world.panj.approach_origin)
	await ticks(36)
	var distant:=ray(Vector3(SEAT_X,1.2,SEAT_Z),Vector3(SEAT_X,.17,SEAT_Z))
	check(distant.get("rid",RID())==carrier and surface_name(distant)==surface_name(down),"distant observation retains exactly the same fixed collider")
	print("PANJ_PHARMACY_CONTACT ",checks-failures,"/",checks)
	await finish()
