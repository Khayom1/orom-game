extends SceneTree
## Empty feature rehearsal. Installs only in the disposable Main test scene,
## after checking exact prior survey and querying actual clear native ground.
const Scene=preload("res://game/main.tscn")
const Building=preload("res://game/lr060_family01_stall.gd")
const Gate=preload("res://game/lr060_stall_gate.gd")
const YARD:=Rect2(-295,756.2,8,6)
const STALL:=Rect2(-293,753.2,4,3)
const ACCESS:=Rect2(-291.9,750.8,1.8,5.4)
var game:Node3D
var stall:Node3D
var checks:Array[Dictionary]=[]
var allowed:=true
var transfers:=0
var floor_ticks:=0

func _initialize()->void:run.call_deferred()

func check(label:String,value:bool,detail:Variant=null)->void:
	checks.append({"check":label,"passed":value,"detail":detail})
	print(("PASS " if value else "FAIL ")+label+" "+str(detail))

func ticks(n:int)->void:
	for i in n:await physics_frame

func _ray(a:Vector3,b:Vector3,mask:int)->Dictionary:
	return game.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,mask))

func _test_actual_footprint()->bool:
	for rect in [YARD,STALL,ACCESS]:
		var span:Rect2=rect.grow(.15)
		var phys:=game.get_world_3d().direct_space_state
		var box:=BoxShape3D.new()
		box.size=Vector3(span.size.x,2.15,span.size.y)
		var center:=span.get_center()
		var q:=PhysicsShapeQueryParameters3D.new()
		q.shape=box;q.transform=Transform3D(Basis.IDENTITY,Vector3(center.x,35.35,center.y));q.collision_mask=1|4|8|16
		if not phys.intersect_shape(q,1).is_empty():return false
		for ix in 7:
			for iz in 8:
				var at:=Vector3(lerpf(span.position.x,span.end.x,float(ix)/6),34,lerpf(span.position.y,span.end.y,float(iz)/7))
				var hit:=_ray(at+Vector3.UP*2,at-Vector3.UP*1,1|16)
				if not game.world_stream.is_ground_ready(at) or hit.is_empty() or absf(hit.position.y-34)>.24:return false
	return true

func tap(id:int,at:Vector2,down:bool)->void:
	var input:=InputEventScreenTouch.new()
	input.index=id;input.position=at;input.pressed=down
	Input.parse_input_event(input);Input.flush_buffered_events()

func look_at_mechanism(item:Node3D)->void:
	game.player.first_person=true
	await ticks(5)
	for i in 2:
		var aim:Vector3=item.interaction_point()-game.camera.global_position
		game.player.yaw=atan2(-aim.x,-aim.z)
		game.player.pitch=atan2(aim.y,Vector2(aim.x,aim.z).length())
		await ticks(6)
	game.interaction.refresh_context()

func _use(item:Node3D,action:StringName)->bool:
	await look_at_mechanism(item)
	if game.interaction.action!=action or game.interaction.target!=item:return false
	var input:Vector2=game.controls.action_centers()[&"context"]
	tap(1,input,true);tap(1,input,false)
	await ticks(3)
	return true

func _walk(goal:Vector3)->bool:
	var ctr:Vector2=game.controls.stick_rest()
	tap(0,ctr,true)
	var move:=InputEventScreenDrag.new()
	move.index=0
	move.position=ctr+Vector2.UP*game.controls.STICK_RADIUS*game.controls.control_scale()*.64
	move.relative=move.position-ctr
	Input.parse_input_event(move);Input.flush_buffered_events()
	var done:=false
	for i in 235:
		var d:Vector3=goal-game.player.global_position;d.y=0
		if d.length()<.22:
			done=true;break
		game.player.yaw=atan2(-d.x,-d.z)
		await physics_frame
		if game.player.is_on_floor() and game.world_stream.is_ground_ready(game.player.global_position):floor_ticks+=1
	tap(0,ctr,false)
	await ticks(6)
	return done and game.player.is_on_floor()

func _width(z:float,closed:bool)->bool:
	for x in [-.89,-.45,0.0,.45,.89]:
		var hit:=_ray(Building.ORIGIN+Vector3(x,1.1,z-.32),Building.ORIGIN+Vector3(x,1.1,z+.32),16)
		if hit.is_empty()==closed:return false
	return true

func _block_at(z:float)->StaticBody3D:
	var b:=StaticBody3D.new()
	b.collision_layer=4;b.collision_mask=0
	b.position=Building.ORIGIN+Vector3(0,0,z)
	var s:=CollisionShape3D.new()
	var box:=BoxShape3D.new();box.size=Vector3(.48,1.16,.49)
	s.shape=box;s.position=Vector3(0,.60,0);b.add_child(s)
	game.add_child(b)
	return b

func run()->void:
	root.size=Vector2i(1280,720)
	game=Scene.instantiate();game.inspection=true
	root.add_child(game)
	Engine.max_fps=0
	game.player.set_physics_process(false);game.player.enabled=false
	game.frame_sampling_active=false
	game.player.global_position=Building.ORIGIN+Vector3(0,.20,-1.56)
	game.player.reset_motion();game._update_rural_observers()
	var site:Node3D
	var ready:=false
	for i in 750:
		await physics_frame
		site=game.rural_world.sites.get(Building.SITE)
		ready=site!=null and game.world_stream.is_area_ready(Building.ORIGIN,25) and game.rural_world._decor.has(Vector2i(-5,11)) and game.rural_world._decor.has(Vector2i(-5,12))
		if ready:break
	var site_clear:=ready and _test_actual_footprint()
	check("actual published #59 footprint/approach still physically clear before instance creation",site_clear)
	if not site_clear:await done();return
	var parcel:Dictionary={}
	for home:Dictionary in site.homes:
		if home.id==Building.HOME:parcel=home.duplicate(true);break
	parcel["site"]=Building.SITE
	var caregiver:Dictionary=game.rural_life.records.get(Building.CARETAKER,{})
	var owned:Dictionary=game.rural_life.capture_state()
	var wild:Dictionary=game.rural_fauna.capture_state()
	stall=Building.new();game.add_child(stall)
	var fake:=parcel.duplicate(true);fake.household="bog_family_02"
	check("wrong-family constructor rejected, actual caregiver/home roster intact",
		not stall.configure_fixture(fake,game.player,func():return allowed) and caregiver.get("home")==Building.HOME and caregiver.get("family")==Building.FAMILY)
	var built:bool=stall.configure_fixture(parcel,game.player,func():return allowed)
	check("empty shell builds once; no stock actor, caretaker, wild herd or world state mutation",
		built and not stall.configure_fixture(parcel,game.player,func():return allowed) and owned==game.rural_life.capture_state()
		and wild==game.rural_fauna.capture_state() and stall.fixture_amounts().active_animals.is_empty() and not stall.fixture_amounts().active_owner)
	if not built:await done();return
	game.interaction.performed.connect(func(kind:StringName,target:Node3D):
		if target in stall.stations and kind in Building.ACTIONS:transfers+=1)
	game.player.enabled=true;game.player.first_person=true;game.player.set_physics_process(true)
	await ticks(24)
	check("two closed physics gates cover the full nominal 1.8m probe band",
		game.player.is_on_floor() and _width(0,true) and _width(3,true))
	var fore:Node3D=stall.gates[0]
	var back:Node3D=stall.gates[1]
	var open:=await _use(fore,&"door_open")
	await ticks(28)
	check("normal context opens both split leaves without a centre post",
		open and fore.fraction==1.0 and _width(0,false))
	var box:=_block_at(0)
	await ticks(3)
	check("actual present obstruction refuses closing without clamping a body",
		fore.occupied() and not fore.use(game.player,&"door_close") and fore.is_open and fore.fraction==1.0)
	box.queue_free()
	await ticks(6)
	var close:bool=fore.use(game.player,&"door_close")
	await ticks(4)
	var in_sweep:=_block_at(0)
	await ticks(28)
	check("late obstruction during travel reverses both panels to open",
		close and fore.reversals==1 and fore.is_open and fore.fraction==1.0)
	in_sweep.queue_free()
	await ticks(6)
	var walked:=await _walk(Building.ORIGIN+Vector3(0,0,1.51))
	check("real thumbstick enters dry stall through clear gate without jump",walked and floor_ticks>40 and game.player.jump_count==0,floor_ticks)
	var first:Dictionary=stall.fixture_amounts()
	var food:=await _use(stall.stations[0],Building.ACTIONS[0])
	var calf:=await _use(stall.stations[1],Building.ACTIONS[1])
	var wet:=await _use(stall.stations[2],Building.ACTIONS[2])
	var mixed:Dictionary=stall.fixture_amounts()
	check("adult, calf and indoor water are independent finite transfers via ordinary UI",
		food and calf and wet and transfers==3 and mixed.troughs==[1,1,1,0] and
		mixed.stock==[first.stock[0]-1,first.stock[1]-1,first.stock[2]-1,first.stock[3]] and
		stall._fills[0].visible and stall._fills[1].visible and stall._fills[2].visible and not stall._fills[3].visible,mixed)
	for i in 3:await _use(stall.stations[0],Building.ACTIONS[0])
	var full:Dictionary=stall.fixture_amounts()
	check("full trough denies extra use and conserved stock changes only three actual units",
		full.troughs[0]==Building.BIN[0] and full.stock[0]==first.stock[0]-Building.BIN[0]
		and stall.stations[0].action_for(game.player)==&"" and not stall.stations[0].use(game.player,Building.ACTIONS[0]))
	var stranger:=CharacterBody3D.new()
	var invalid_actor:bool=not stall.stations[1].use(stranger,Building.ACTIONS[1])
	stranger.free()
	allowed=false
	var denied:bool=not stall.stations[1].use(game.player,Building.ACTIONS[1]) and back.action_for(game.player)==&""
	allowed=true
	var own_copy:Dictionary=stall.fixture_amounts()
	own_copy.stock[0]=-200
	check("foreign viewer, missing authority, forged action and mutated snapshot cannot change fixture amounts",
		invalid_actor and denied and not stall.stations[1].use(game.player,Building.ACTIONS[2]) and stall.fixture_amounts()==full)
	var back_open:=await _use(back,&"door_open")
	await ticks(28)
	var to_yard:=await _walk(Building.ORIGIN+Vector3(0,0,4.78))
	check("real passage through second independently open 1.8m gate from stall into yard",
		back_open and back.fraction==1.0 and _width(3,false) and to_yard)
	var near_water:=await _walk(Building.ORIGIN+Vector3(1.65,0,4.58))
	var yard:=await _use(stall.stations[3],Building.ACTIONS[3])
	check("independent protected yard water transfer works after actual ground approach",
		near_water and yard and stall.fixture_amounts().troughs[3]==1 and stall._fills[3].visible,stall.fixture_amounts())
	var roof:=_ray(Building.ORIGIN+Vector3(1,4,1.45),Building.ORIGIN+Vector3(1,.3,1.45),1)
	var meshes:Array[Node]=stall.find_children("*","MeshInstance3D",true,false)
	var geometry:=0
	for mesh:MeshInstance3D in meshes:
		geometry+=mesh.mesh.get_faces().size()/3
	var shapes:=stall.find_children("*","CollisionShape3D",true,false).size()
	check("real overhead roof and mobile-bounded assembled mesh/physics, still empty and unowned",
		not roof.is_empty() and stall.is_ancestor_of(roof.collider) and roof.position.y-Building.ORIGIN.y>2.2
		and meshes.size()<=10 and shapes<=25 and geometry>240 and geometry<=3000
		and stall.fixture_amounts().active_animals.is_empty() and not stall.fixture_amounts().active_owner,
		{"meshes":meshes.size(),"triangles":geometry,"shapes":shapes,"floor_ticks":floor_ticks})
	await done()

func done()->void:
	var passed:=checks.all(func(row):return row.passed)
	var f:=FileAccess.open("res://build/lr060-family01-stall.json",FileAccess.WRITE)
	f.store_string(JSON.stringify({"passed":passed,"checks":checks,"engine":Engine.get_version_info().string,
		"scope":"Actual empty Main fixture view/collisions and interaction only. No animal or ownership activation, device or save evidence."},"\t"))
	f.close()
	game.soundscape.shutdown()
	var timeout:=Time.get_ticks_msec()+1800
	while not game.soundscape.playbacks_retired() and Time.get_ticks_msec()<timeout:await process_frame
	game.queue_free()
	await ticks(12)
	print("OROM_FAMILY01_STALL_"+("OK" if passed else "FAIL")+" checks="+str(checks.size()))
	quit(0 if passed else 1)
