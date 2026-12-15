extends SceneTree
## Fresh recovered module evidence, using real surveyed terrain and capsules.
const Fauna=preload("res://game/rural_fauna.gd")
const Layout=preload("res://game/rural_layout.gd")
var checks:Array=[]
var world:Node3D
var fauna:Node3D
var player:Node3D

func _initialize() -> void:_run.call_deferred()
func check(label:String,passed:bool,detail:Variant="") -> void:
	checks.append({"test":label,"passed":passed,"detail":detail});print(("PASS " if passed else "FAIL ")+label+" "+str(detail))
func frames(count:int) -> void:
	for i in count:await physics_frame
func terrain() -> void:
	var vertices:=PackedVector3Array()
	for x in range(334,423):
		for z in range(1338,1438):
			var a:=Vector3(x,Layout.height(x,z),z);var b:=Vector3(x+1,Layout.height(x+1,z),z)
			var c:=Vector3(x,Layout.height(x,z+1),z+1);var d:=Vector3(x+1,Layout.height(x+1,z+1),z+1)
			vertices.append_array(PackedVector3Array([a,b,c,b,d,c]))
	var body:=StaticBody3D.new();var shape:=CollisionShape3D.new();var mesh:=ConcavePolygonShape3D.new()
	mesh.set_faces(vertices);shape.shape=mesh;body.add_child(shape);world.add_child(body)

func _run() -> void:
	Engine.max_fps=0
	world=Node3D.new();root.add_child(world);terrain()
	player=Node3D.new();player.position=Vector3(0,7,20);world.add_child(player)
	fauna=Fauna.new();world.add_child(fauna);fauna.setup(player,null,null)
	check("four stable initial identities validate",fauna.records.size()==4 and fauna.valid_state(fauna.capture_state()))
	await frames(20)
	check("far simulation has no physical goat or refuge",fauna.bodies.is_empty() and fauna._refuge==null,fauna.diagnostics())
	var before:Dictionary=fauna.capture_state()
	for i in 10:fauna._physics_process(.21)
	check("far needs and time advance without physical nodes",fauna.clock>before.clock+2 and fauna.bodies.is_empty())
	var bads:Array=[]
	for change in ["duplicate","nan","type","position","velocity","needs","clock","unknown_state","oversize"]:
		var bad:Dictionary=fauna.capture_state()
		match change:
			"duplicate":bad.goats[1].id=bad.goats[0].id
			"nan":bad.goats[0].phase=NAN
			"type":bad.goats[0].arrived="true"
			"position":bad.goats[0].position=Vector3(0,0,0)
			"velocity":bad.goats[0].velocity=Vector3(6,0,0)
			"needs":bad.goats[0].hunger=2.0
			"clock":bad.clock=INF
			"unknown_state":bad.goats[0].state="teleport"
			"oversize":bad.extra="x".repeat(9000)
		bads.append(bad)
	var unchanged:Dictionary=fauna.capture_state()
	var rejected:=true
	for bad in bads:rejected=rejected and not fauna.valid_state(bad) and not fauna.receive_state(bad) and not fauna.restore_state(bad)
	check("malformed state is rejected transactionally",rejected and var_to_bytes(unchanged)==var_to_bytes(fauna.capture_state()),bads.size())
	player.position=Vector3(358,Layout.walk_height(358,1380),1380);fauna.set_observers([player.position])
	await frames(50)
	check("near observer creates exactly four real capsules",fauna.bodies.size()==4 and fauna._refuge!=null,fauna.diagnostics())
	var bones:=true;var floor_count:=0
	for goat in fauna.bodies.values():bones=bones and goat.skeleton!=null and goat.skeleton.get_bone_count()==15;floor_count+=int(goat.is_on_floor())
	check("actual imported animals have the15-bone skin and terrain support",bones and floor_count==4,{"supported":floor_count})
	var roof:=true
	for i in 4:roof=roof and fauna.has_physical_roof(fauna.shelter_point(i))
	check("all four refuge goals have a real collision roof",roof)
	var goat:CharacterBody3D=fauna.bodies.pasture_01
	var start:Vector3=goat.global_position
	fauna._set_goal(goat.record,"walk",fauna.ground(start+Vector3(0,0,-4)),20)
	var previous:=goat.global_position;var largest:=0.0
	for i in 380:
		await physics_frame;largest=maxf(largest,previous.distance_to(goat.global_position));previous=goat.global_position
	check("near animal really walks with bounded capsule motion",goat.global_position.distance_to(start)>3.5 and largest<.065,{"distance_m":goat.global_position.distance_to(start),"largest_step_m":largest})
	var reference:Dictionary=goat.record
	var snapshot:Dictionary=fauna.capture_state();snapshot.goats[0].hunger=.41
	check("network receive preserves the body record reference",fauna.receive_state(snapshot) and is_same(reference,fauna.records[0]) and is_equal_approx(float(goat.record.hunger),.41))
	fauna.apply_conditions({"shelter":true,"rain":.7,"hour":17.0})
	for i in 2200:
		await physics_frame
		var all_inside:=true
		for row:Dictionary in fauna.records:all_inside=all_inside and row.state=="shelter" and row.arrived
		if all_inside:break
	var sheltered:=true;var positions:Array=[]
	for row:Dictionary in fauna.records:sheltered=sheltered and row.state=="shelter" and row.arrived and fauna.has_physical_roof(row.position);positions.append(row.position)
	check("storm triggers physical walking into each supported refuge place",sheltered,positions)
	fauna.role_changed(true);await frames(25)
	var passive:bool=fauna.bodies.size()==4
	for body in fauna.bodies.values():passive=passive and body.replica and body.collision_layer==0 and body.collision_mask==0
	var remote_clock:float=fauna.clock;await frames(20)
	check("replica shows skins without independent AI clock or collision impulses",passive and is_equal_approx(remote_clock,fauna.clock))
	fauna.role_changed(false);await frames(20)
	fauna.apply_conditions({"hour":12.0,"shelter":false,"rain":0.0})
	var restore:Dictionary=fauna.default_state();restore.clock=100.0
	for row:Dictionary in restore.goats:row.until=110.0;row.hunger=.33
	check("restoring a checkpoint retires old physical writers before replacement",fauna.restore_state(restore) and fauna.bodies.is_empty())
	await frames(25)
	check("restored identities materialize once at the saved positions",fauna.bodies.size()==4 and fauna.records[0].position.distance_to(restore.goats[0].position)<.12)
	player.position=Vector3(0,7,20);fauna.set_observers([player.position]);await frames(25)
	check("observer departure removes every physics body and refuge",fauna.bodies.is_empty() and fauna._refuge==null)
	var restored_before_setup:=Fauna.new();var state:Dictionary=fauna.capture_state();state.goats[2].thirst=.73
	check("cold restore before setup survives setup initialization",restored_before_setup.restore_state(state))
	world.add_child(restored_before_setup);restored_before_setup.setup(player,null,null)
	check("setup keeps restored needs and stable identity",is_equal_approx(float(restored_before_setup.records[2].thirst),.73) and restored_before_setup.clock==state.clock)
	# A second disclosed spawn fixture starts2m west of the real water bank;
	# the actual capsule, head bones and contact predicate must do the rest.
	var drink:Dictionary=fauna.default_state();drink.clock=200.0
	for row:Dictionary in drink.goats:
		row.goal=fauna.drink_point(row.index);row.position=fauna.ground(row.goal+Vector3(-2,0,0))
		row.state="drink";row.arrived=false;row.thirst=.92;row.yaw=-PI*.5;row.until=260.0
	fauna.apply_conditions({"hour":12.0,"shelter":false,"rain":0.0})
	fauna.restore_state(drink);player.position=fauna.ground(Vector3(387,0,1360));fauna.set_observers([player.position])
	await frames(700)
	var contact:=true;var drank:=true;var mouths:Array=[]
	for row:Dictionary in fauna.records:
		var animal:CharacterBody3D=fauna.bodies.get(row.id)
		var mouth:Vector3=animal.muzzle_position() if animal!=null else Vector3.INF
		mouths.append({"id":row.id,"mouth":mouth,"water":Layout.water_height(mouth.x,mouth.z),"thirst":row.thirst,"position":row.position,"goal":row.goal})
		contact=contact and animal!=null and row.arrived and fauna._water_contact(row)
		drank=drank and float(row.thirst)<.80
	check("near drinking requires actual muzzle contact with the surveyed stream",contact,mouths)
	check("real water contact reduces all four thirst needs",drank)
	var failures:=checks.filter(func(item):return not item.passed).size()
	DirAccess.make_dir_recursive_absolute("res://build")
	var output:=FileAccess.open("res://build/rural-fauna.json",FileAccess.WRITE);output.store_string(JSON.stringify({"checks":checks,"failed":failures,"scope":"Fresh recovered source; native Godot4.6.3 actual capsule/rig/roof and state tests"},"  "));output.close()
	world.queue_free();await frames(5)
	print("OROM_RURAL_FAUNA_OK checks=",checks.size()," failures=",failures)
	quit(0 if failures==0 else 1)
