extends SceneTree
## Exact three-person porch jam observed in the retained residents CI fixture.
## Only initial conditions are arranged. All subsequent movement, collision,
## opening of doors and assigned-room arrival use production code.
const Shore=preload("res://game/shore.gd")
const Lodges=preload("res://game/lodges.gd")
const Life=preload("res://game/living_world.gd")
const JAM_POSITIONS=[Vector3(-4.772325,1.395599,14.77323),Vector3(-5.876997,1.489719,15.10295),Vector3(-5.276124,1.490523,15.10066)]
var checks:Array[Dictionary]=[]
var world:Node3D

func _initialize()->void:run.call_deferred()
func check(title:String,passed:bool,detail:Variant="")->void:
	checks.append({"test":title,"passed":passed,"detail":detail})
	print(("PASS " if passed else "FAIL ")+title+" "+str(detail))

func run()->void:
	Engine.max_fps=0
	world=Node3D.new();root.add_child(world)
	Shore.build_land(world,StandardMaterial3D.new())
	var lodge:=Lodges.new();world.add_child(lodge)
	var observer:=Node3D.new();observer.position=Vector3(21,2,6);world.add_child(observer)
	var life:=Life.new();life.save_enabled=false;life.lodges=lodge;world.add_child(life)
	life.setup(observer,Shore.height,false)
	life.rain=.76;life.hour=12;life.automatic_weather=false;life.time_scale=0
	life.set_process(false)
	for actor in life.humans:actor.set_physics_process(false)
	for bird in life.birds:bird.set_physics_process(false)
	for i in 10:
		await physics_frame
		if life.nav_ready:break
	check("real beach collision mesh and lodge grid are ready",life.nav_ready)
	var actors:Array=[life.humans[2],life.humans[3],life.humans[4]]
	var routes_valid:=true
	for index in 3:
		var actor=actors[index]
		actor.global_position=JAM_POSITIONS[index]
		actor.velocity=Vector3.ZERO
		actor._last_position=actor.global_position
		actor.state="shelter";actor.state_age=0;actor.state_duration=65
		actor._decision_timer=.1*index
		actor.destination=life.choose_destination(actor,"shelter")
		actor.route=life.guide(actor,actor.destination)
		routes_valid=routes_valid and actor.has_seat and not actor.route.is_empty() and actor.destination.distance_to(lodge.rooms[actor.model_index-1].global_position)<.001
		actor.set_physics_process(true)
	check("crossing guests retain their real assigned-room routes",routes_valid)
	var previous:Array=[]
	for actor in actors:previous.append(actor.global_position)
	var maximum_step:=0.0
	var minimum_separation:=INF
	var arrived:=false
	var elapsed:=0
	for tick in 1200:
		await physics_frame
		elapsed=tick+1
		arrived=true
		for index in 3:
			var actor=actors[index]
			maximum_step=maxf(maximum_step,actor.global_position.distance_to(previous[index]))
			previous[index]=actor.global_position
			arrived=arrived and actor.seated and actor.global_position.distance_to(lodge.rooms[actor.model_index-1].global_position)<.045
			for other in range(index+1,3):
				var gap:Vector3=actor.global_position-actors[other].global_position
				gap.y=0
				minimum_separation=minf(minimum_separation,gap.length())
		if arrived:break
	check("three original guests resolve the crossing and reach their rooms",arrived,{"physics_ticks":elapsed,"positions":actors.map(func(actor):return actor.global_position)})
	check("collision walking has no teleport or exaggerated recovery step",maximum_step<.08,maximum_step)
	check("passing capsules preserve physical personal separation",minimum_separation>.58,minimum_separation)
	check("movement retains solid person player and door collision masks",actors.all(func(actor):return actor.collision_mask==(1|2|4|16)))
	var slides:=0
	for door in lodge.doors:slides+=door.slides
	check("shared entry and three bedroom doors physically open",slides>=5,slides)
	for i in 180:await physics_frame
	check("doors close after the last real walker clears",lodge.doors.all(func(door):return door.fraction==0.0))
	var passed:=checks.all(func(item):return item.passed)
	var file:=FileAccess.open("res://build/guest-crowd.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"passed":passed,"checks":checks,"engine":Engine.get_version_info().string,"scope":"Actual production beach terrain, three physical guest capsules, real lodges and assigned-room doors; no visual or device-performance claim"},"\t"));file.close()
	world.queue_free()
	for i in 5:await physics_frame
	print("OROM_GUEST_CROWD_OK "+str(checks.size()) if passed else "OROM_GUEST_CROWD_FAILED")
	quit(0 if passed else 1)
