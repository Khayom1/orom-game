extends SceneTree
## Verify the actual shared production road resources and support through native
## Yozgand-to-Panj world assembly. Headless is NOT rendering/FPS validation.
const WORLD = preload("res://game/yozgand/yozgand_real.tscn")
const ASPHALT = preload("res://assets/yozgand_real/materials/road_asphalt_2k.webp")
const GRAVEL = preload("res://assets/yozgand_real/materials/road_gravel_2k.webp")

var checks := 0
var failures := 0
func _initialize() -> void:
	run.call_deferred()
func require(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("PAVEMENT_PHOTO_FAIL ",label)
func check_mat(mat: ShaderMaterial, label: String) -> void:
	require(is_instance_valid(mat),label+" material exists")
	if mat == null:return
	require(mat.get_shader_parameter("road_photo_ready")==true,label+" new surface enabled")
	require(mat.get_shader_parameter("road_asphalt_detail")==ASPHALT,label+" shared original 2K asphalt")
	require(mat.get_shader_parameter("road_gravel_detail")==GRAVEL,label+" shared original 2K gravel")
func run() -> void:
	require(ASPHALT.get_width()==2048 && ASPHALT.get_height()==2048,"asphalt 2048x2048")
	require(GRAVEL.get_width()==2048 && GRAVEL.get_height()==2048,"gravel 2048x2048")
	var world:=WORLD.instantiate() as Node3D
	root.add_child(world)
	for i in range(90):
		if world.build_ok:break
		await process_frame
	require(world.build_ok && is_instance_valid(world.corridor) && is_instance_valid(world.panj),"actual district build")
	if not world.build_ok or not is_instance_valid(world.corridor):quit(1);return
	var road:=world.get_node("RoadsFieldsAndRills/RoadFieldSurface") as MeshInstance3D
	require(road.mesh.get_surface_count()==1,"one original road-field draw surface")
	var shared:=road.get_active_material(0) as ShaderMaterial
	check_mat(shared,"mapped Yozgand/Panj quarter streets")
	require(is_instance_valid(world.panj_quarter) && world.panj_quarter.street==shared,"Panj pages reuse same material")
	var corridor:Node3D=world.corridor
	check_mat(corridor.road_mat,"streamed inter-town pavement")
	require(absf(corridor.length_m-7201.34)<5.0,"original full route length")
	# Bounded real road support witnesses at representative stations.
	for station:float in [2.0,1350.0,3550.0,5750.0,corridor.length_m-25.0]:
		var center:Vector3=corridor.point_at(station)
		world.set_visit_focus(center)
		await physics_frame
		await physics_frame
		var tangent:Vector3=corridor.point_at(station+.3)-corridor.point_at(station-.3)
		var across:=Vector3(tangent.z,0.,-tangent.x).normalized()
		var space:=root.get_world_3d().direct_space_state
		for offset:float in [-1.1,0.0,1.1]:
			var foot:=center+across*offset
			var hit:=space.intersect_ray(PhysicsRayQueryParameters3D.create(foot+Vector3.UP*1.0,foot-Vector3.UP*.45))
			require(not hit.is_empty() && hit.normal.y>.80 && absf(hit.position.y-center.y)<.38,"supported native road %.1f / %.1f"%[station,offset])
	var end:Vector3=corridor.point_at(corridor.length_m)
	world.set_visit_focus(end)
	var panj:Node3D=world.panj
	for i in range(100):
		if panj.built:break
		await process_frame
	require(panj.built && panj.art.size()==6,"real Panj arrival and six civic sites")
	if panj.built:
		var road_arrival:=panj.get_node("ArrivalPaving") as MeshInstance3D
		check_mat(road_arrival.get_active_material(0) as ShaderMaterial,"Panj native approach")
		var plaza:=panj.get_node("PanjPublicRealm/CourtAndCrossings") as MeshInstance3D
		check_mat(plaza.get_active_material(0) as ShaderMaterial,"Panj civic tarmac")
		require(road_arrival.get_active_material(0).get_shader_parameter("ground_only")==false,"road mode, not terrain bypass")
	print("PANJ_PAVEMENT_PHOTO ",checks-failures,"/",checks," route_m=",corridor.length_m," street_triangles=",road.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size()/3," texture_size=",ASPHALT.get_size()," texture_formats=",ASPHALT.get_image().get_format(),"/",GRAVEL.get_image().get_format())
	world.queue_free()
	await process_frame
	quit(0 if failures==0 else 1)
