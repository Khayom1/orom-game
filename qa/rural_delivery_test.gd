extends SceneTree
## Actual streamed terrain, full Settlement, real population/cargo and controller.
const Life=preload("res://game/rural_life.gd")
const Layout=preload("res://game/rural_layout.gd")
const Settlement=preload("res://game/settlement.gd")
const Stream=preload("res://game/world_stream.gd")
const Pickup=preload("res://game/rural_pickup.gd")
const Climate=preload("res://game/climate.gd")
class FixtureWorld extends Node3D:
	signal site_loaded(id: String,site: Node3D)
	signal site_unloading(id: String,site: Node3D)
	var sites: Dictionary={}
	var stream: Node3D
	func ground_height(x: float,z: float) -> float:return Layout.walk_height(x,z)
	func is_ground_ready(at: Vector3) -> bool:return stream.is_ground_ready(at)
var checks: Array[Dictionary]=[]
var world: FixtureWorld
var life: Node3D
var observer: CharacterBody3D
var car: RigidBody3D
var phases: Array=[]
var controller_phases: Array=[]
var peak_owner_step:=0.0
var walk_before_board:=0.0
var capture: Dictionary={}

func _initialize() -> void:_run.call_deferred()
func check(label: String,ok: bool,detail: Variant="") -> void:
	checks.append({"test":label,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))
func frames(count: int) -> void:
	for i in count:await physics_frame
func car_state() -> Array:
	return [{"id":"bogiston_pickup","transform":car.global_transform}]

func _run() -> void:
	Engine.max_fps=0
	world=FixtureWorld.new();root.add_child(world)
	world.stream=Stream.new();world.add_child(world.stream)
	var material:=StandardMaterial3D.new();world.stream.configure(material)
	world.stream.set_observers([Vector3(-250,34,800),Vector3(-235,34,840)])
	var deadline:=Time.get_ticks_msec()+30000
	while Time.get_ticks_msec()<deadline:
		if world.stream.is_area_ready(Vector3(-250,34,800),55):break
		await process_frame
	var ready: bool=world.stream.is_area_ready(Vector3(-250,34,800),55)
	check("actual streamed village ground is ready before either NPC or pickup starts",ready,world.stream.diagnostics())
	if not ready:await finish();return
	observer=CharacterBody3D.new();observer.position=Vector3(-250,34.03,800);world.add_child(observer)
	var climate:=Climate.new();climate.conditions=Climate.sample(9.7)
	var site:=Settlement.new();site.configure_site(Layout.VILLAGES[0]);site.configure(Layout.walk_height,climate);world.add_child(site);world.sites.bogiston=site
	car=Pickup.new();car.configure_owned({"id":"bogiston_pickup","owner":"bog_aziz","home":"bog_home_03"},Layout.walk_height,climate)
	car.position=Vector3(-235,34.75,840);car.rotation.y=0;car.audio_enabled=false;world.add_child(car);car.set_observer(observer.position)
	life=Life.new();life.save_enabled=false;world.add_child(life);life.setup(observer,world,climate,false)
	life.apply_conditions({"hour":9.7,"day":0,"rain":0.0,"wind":.2,"fog":0.0})
	var owner: CharacterBody3D=life.resident_by_id("bog_aziz")
	var origin: Vector3=owner.global_position
	var last:=origin
	var previous_phase:=""
	var pinned_checked:=false
	var done:=false
	for frame in 24000:
		await physics_frame
		var phase:=str(life.delivery.phase)
		if phase!=previous_phase:phases.append({"phase":phase,"clock":life.clock_seconds,"owner":owner.position,"car":car.position});previous_phase=phase;print("DELIVERY_PHASE ",phase," ",life.clock_seconds," ",life.delivery.diagnostics())
		if str(life.driver.state) not in controller_phases:controller_phases.append(str(life.driver.state))
		var moved:=owner.global_position.distance_to(last)
		if phase=="approach" or life.driver.state=="approach":walk_before_board+=moved
		if not owner.seated:peak_owner_step=maxf(peak_owner_step,moved)
		last=owner.global_position
		if life.driver.state=="drive" and not pinned_checked:
			pinned_checked=true
			check("driver departure is preceded by actual walking from the owner's home",walk_before_board>12 and owner.position.distance_to(origin)>20,{"walked_m":walk_before_board,"origin":origin,"seat_position":owner.position})
			life.set_observers([Vector3(0,6.5,155)]);life._update_near_sites()
			check("active owner retains the same body and home site when a human observer leaves",life.near_sites.has("bogiston") and life.resident_by_id("bog_aziz")==owner and "bogiston" in life.retained_sites())
			life.set_observers([observer.position])
			capture={"life":life.save_state(),"trip":life.capture_trip_state(),"cars":car_state(),"cargo":car.cargo_manifest(),"car_transform":car.global_transform}
			check("actual moving-driver save validates identity, seat and car together",life.valid_trip_state(capture.trip,capture.life,capture.cars) and capture.trip.seated,capture.trip)
			var bad: Dictionary=capture.trip.duplicate(true);bad.actor_id="bog_rustam"
			check("another household cannot claim the saved driver seat",not life.valid_trip_state(bad,capture.life,capture.cars))
		if life.delivery.delivered==4 and life.delivery.phase=="idle":done=true;break
	check("complete owner job traverses approach, drive, unloading and staffed handoff",done and phases.map(func(row):return row.phase).has("unload") and phases.map(func(row):return row.phase).has("handoff"),{"phases":phases,"diagnostics":life.delivery.diagnostics(),"owner":owner.position,"owner_goal":owner.goal_id,"owner_route":owner.route.size()})
	check("one finite delivery removes exactly one visible crate and twenty kilograms",done and car.cargo_manifest().size()==5 and absf(car.cargo_mass_kg-100)<.01 and life.delivery.completed==1 and life.delivery.delivered==4,{"cargo":car.cargo_manifest(),"mass_kg":car.cargo_mass_kg,"stock":life.services.bogiston.stock})
	check("neither boarding nor the walking delivery teleports the owner",peak_owner_step<.25,peak_owner_step)
	check("delivery completes only after physical rear access and leaves no ghost seat",done and car.seat_of(owner)==-1 and not owner.get_meta("npc_trip_active",false) and not owner.has_seat and life.records.bog_aziz.food_carried==0)
	if not done:await finish();return
	check("the unattended rear gate closes after the owner carries supplies away",car.doors[5].fraction<.01 and not car.doors[5].is_open)
	life.apply_conditions({"hour":9.7,"day":1,"rain":0.0,"wind":.2,"fog":0.0})
	var repeated:=false
	# The second trip overlaps the employees' real home meal/rest commute.
	# Keep the complete physical handoff assertion, with a bounded400s budget
	# for the measured two80m walks, recovery and the owner's return from home.
	for frame in 24000:
		await physics_frame
		if life.delivery.delivered==8 and life.delivery.phase=="idle":repeated=true;break
	check("a later day repeats the real circuit from the unloading pad without a U-turn or refill",repeated and life.delivery.completed==2 and car.cargo_manifest().size()==4 and absf(car.cargo_mass_kg-80)<.01,{"delivery":life.delivery.diagnostics(),"clock":life.clock_seconds,"car":car.position,"owner":owner.position,"goal":owner.goal_id,"service":life.service_status("bogiston")})
	if not repeated:await finish();return
	# Replay the captured checkpoint only after the real controller is idle.
	# The car is restored stopped, exactly as WorldSave does, and recovery must
	# use the ordinary supported exit before normal home planning resumes.
	car.global_transform=capture.car_transform;car.linear_velocity=Vector3.ZERO;car.angular_velocity=Vector3.ZERO;car.reset_controls();car.engine_running=false
	car.restore_cargo_manifest(capture.cargo)
	var restored: bool=life.restore_state(capture.life) and life.restore_trip_state(capture.trip)
	check("cold moving-trip checkpoint restores the measured car and stable owner",restored)
	await frames(3)
	var resumed:=false
	var body_count:=0
	for frame in 1800:
		await physics_frame
		owner=life.resident_by_id("bog_aziz")
		if owner!=null and not life.driver.is_active() and not owner.get_meta("npc_trip_active",false) and owner.is_physics_processing() and life.delivery._recovery.is_empty():resumed=true;break
	for actor in get_nodes_in_group("orom_human"):
		if actor.get("actor_id")=="bog_aziz":body_count+=1
	check("interrupted trip safely exits at the saved car and restores real walking once",resumed and body_count==1 and owner!=null and car.seat_of(owner)==-1 and owner.global_position.distance_to(car.global_position)<6 and life.delivery.delivered==0,{"owner":owner.position if owner!=null else Vector3.ZERO,"car":car.position,"driver":life.driver.diagnostics(),"body_count":body_count,"physics":owner.is_physics_processing() if owner!=null else false})
	check("restored interrupted drive does not earn cargo or stock",car.cargo_manifest().size()==6 and life.delivery.completed==0 and life.delivery.delivered==0)
	await finish()

func finish() -> void:
	var ok:=checks.all(func(value):return bool(value.passed))
	var file:=FileAccess.open("res://build/rural-delivery.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"passed":ok,"checks":checks,"phases":phases,"controller_phases":controller_phases,"scope":"Actual native streamed terrain, complete Settlement collision, real household body and finite pickup cargo; not Android or audible microphone QA."},"\t"));file.close()
	world.stream.shutdown();world.queue_free();await frames(8)
	print("OROM_RURAL_DELIVERY_"+("OK" if ok else "FAILED")+" "+str(checks.size()))
	quit(0 if ok else 1)
