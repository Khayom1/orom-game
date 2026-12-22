extends SceneTree
const World=preload("res://game/rural_world.gd")
const Rural=preload("res://game/rural_layout.gd")
const Climate=preload("res://game/climate.gd")
var checks: Array[Dictionary]=[]
func _initialize() -> void: run.call_deferred()
func check(label:String,passed:bool,detail:Variant="") -> void:
	checks.append({"test":label,"passed":passed,"detail":detail});print(("PASS " if passed else "FAIL ")+label+" "+str(detail))
func wait_site(world:Node3D,id:String) -> bool:
	var deadline:=Time.get_ticks_msec()+25000
	while Time.get_ticks_msec()<deadline:
		await process_frame
		if world.sites.has(id): return true
	return false
func run() -> void:
	Engine.max_fps=60
	var scene:=Node3D.new();root.add_child(scene)
	var player:=CharacterBody3D.new();player.position=Vector3(-250,34.05,750);scene.add_child(player)
	var world:=World.new();scene.add_child(world);world.setup(player,Climate.new(),null)
	var tree_triangles:Array[int]=[]
	for lod in world._tree_lods:
		var count:=0
		for mesh in lod:
			for surface in mesh.get_surface_count():count+=mesh.surface_get_array_index_len(surface)/3
		tree_triangles.append(count)
	check("shared tree LOD removes distant leaf geometry within the mobile budget",tree_triangles.size()==3 and tree_triangles[2]<tree_triangles[0]*.25 and tree_triangles[1]<tree_triangles[0]*.60,tree_triangles)
	check("Bogiston is streamed before physical people activate",await wait_site(world,"bogiston"),world.diagnostics())
	if not world.sites.has("bogiston"):quit(1);return
	var bog: Node3D=world.sites.bogiston
	check("new settlement has three furnished homes with six private beds",bog.homes.size()==3 and bog.diagnostics().beds==6)
	check("bakery is an enterable actual building with ten working doors",bog.service_kind=="bakery" and bog.doors.size()==10 and bog.under_roof(bog.service_counter+Vector3.UP))
	var foliage_clear:=true
	for building in bog.buildings:
		for child in building.get_children():
			if child is MultiMeshInstance3D and child.name=="VillageTreeLeaves":
				foliage_clear=foliage_clear and not child.get_aabb().intersects(AABB(Vector3(-5.9,.15,-5.2),Vector3(11.8,2.85,10.4)))
	check("full garden canopy envelopes remain outside actual house and bakery interiors",foliage_clear)
	var supported:=true;var markers:=0
	for home in bog.homes:
		for bed in home.beds:
			var ray:=PhysicsRayQueryParameters3D.create(bed.approach+Vector3.UP*.25,bed.approach-Vector3.UP*.10,1)
			var hit: Dictionary=world.get_world_3d().direct_space_state.intersect_ray(ray)
			supported=supported and not hit.is_empty() and absf(hit.position.y-34)<.01
			markers+=1
	check("all new assigned beds have physical floor support",supported and markers==6)
	bog.doors[0]._set_open(true,1000)
	await create_timer(.5).timeout
	var saved:=world.capture_state()
	check("door state snapshot is bounded to stable site identities",saved.version==1 and saved.doors.bogiston[0]==true)
	player.position=Vector3(280,92.05,1500);world.set_observers([player.position])
	check("Chashmasor loads at a distinct actual higher world location",await wait_site(world,"chashmasor"),world.diagnostics())
	check("departed village geometry and counters unload",not world.sites.has("bogiston") and world.sites.size()==1)
	check("workshop has its own staff and service positions",world.sites.chashmasor.service_kind=="workshop" and world.sites.chashmasor.service_counter.distance_to(world.sites.chashmasor.service_staff)>1.0)
	world.receive_state(saved)
	player.position=Vector3(-250,34.05,750);world.set_observers([player.position])
	check("return loads the same three household homes",await wait_site(world,"bogiston"))
	check("streaming restores the real door state",world.sites.bogiston.doors[0].is_open)
	check("decor geometry remains capped through distant visits",world.diagnostics().decor_cells<=world.MAX_DECOR,world.diagnostics())
	var invalid: Dictionary={"version":1,"doors":{"bogiston":["bad"]}}
	world.receive_state(invalid)
	check("malformed network door state is rejected atomically",world.sites.bogiston.doors[0].is_open)
	var passed:=checks.all(func(c):return c.passed)
	DirAccess.make_dir_recursive_absolute("res://build")
	var file:=FileAccess.open("res://build/rural-content.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"checks":checks,"passed":passed,"diagnostics":world.diagnostics()},"\t"));file.close()
	scene.queue_free()
	for i in 8: await process_frame
	print("OROM_RURAL_CONTENT_OK "+str(checks.size()) if passed else "OROM_RURAL_CONTENT_FAILED")
	quit(0 if passed else 1)
