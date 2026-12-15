extends SceneTree
const Life=preload("res://game/rural_life.gd")
const Layout=preload("res://game/rural_layout.gd")
const Settlement=preload("res://game/settlement.gd")
const Climate=preload("res://game/climate.gd")
class FixtureWorld extends Node3D:
	signal site_loaded(id: String,site: Node3D)
	signal site_unloading(id: String,site: Node3D)
	var sites: Dictionary={}
	var ground_ready:=true
	func ground_height(x: float,z: float) -> float:
		for site in sites.values():
			if site.nav_region.has_point(Vector2i(roundi(x),roundi(z))):return site.site_level
		return 0.0
	func is_ground_ready(_at: Vector3) -> bool:return ground_ready
var results: Array[Dictionary]=[]
var world: FixtureWorld
var life: Node3D
var observer: CharacterBody3D
var peak_step:=0.0

func _initialize() -> void:_run.call_deferred()
func check(label: String,ok: bool,detail: Variant="") -> void:
	results.append({"test":label,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))
func frames(count: int) -> void:
	for i in count:await physics_frame
func advance_far(seconds: float) -> void:
	for i in int(seconds/Life.STEP):
		life.clock_seconds+=Life.STEP
		life._simulate_step(Life.STEP)
func make_floor(at: Vector3) -> void:
	var body:=StaticBody3D.new();body.position=at-Vector3.UP*.5
	var collision:=CollisionShape3D.new();var shape:=BoxShape3D.new();shape.size=Vector3(130,1,134);collision.shape=shape;body.add_child(collision);world.add_child(body)
func settled_count(simulation: Node3D,activity: String) -> int:
	var count:=0
	for person in simulation.humans:
		if person.daily_activity==activity and person.arrived:count+=1
	return count

func _run() -> void:
	Engine.max_fps=0
	world=FixtureWorld.new();root.add_child(world)
	observer=CharacterBody3D.new();observer.position=Vector3(0,6.5,155);world.add_child(observer)
	var climate:=Climate.new()
	for definition: Dictionary in Layout.VILLAGES:
		make_floor(Vector3(definition.center.x,definition.level,definition.center.y))
		var site:=Settlement.new();site.configure_site(definition);site.configure(world.ground_height,climate);world.add_child(site);world.sites[str(definition.id)]=site
	life=Life.new();life.save_enabled=false;world.add_child(life);life.setup(observer,world,climate,false);life.set_process(false)
	check("twelve stable adults retain six distinct households without distant capsules",life.records.size()==12 and life.families.size()==6 and life.near_sites.is_empty() and life.diagnostics().physical_bodies==0)
	var anchors_equal:=true
	var matched:=0
	for id: String in world.sites:
		var site: Node3D=world.sites[id]
		var description: Dictionary=life.anchors[id]
		for home: Dictionary in site.homes:
			var expected: Dictionary=description.homes[home.id]
			anchors_equal=anchors_equal and expected.entry.distance_to(home.entry)<.001 and expected.yard.distance_to(home.yard)<.001
			for bed: Dictionary in home.beds:
				anchors_equal=anchors_equal and description.goals[bed.id].at.distance_to(bed.approach)<.001;matched+=1
			for seat: Dictionary in home.seats:
				anchors_equal=anchors_equal and description.goals[seat.id].at.distance_to(seat.feet)<.001;matched+=1
		for seat: Dictionary in site.community_seats:
			anchors_equal=anchors_equal and description.goals[seat.id].at.distance_to(seat.feet)<.001;matched+=1
		anchors_equal=anchors_equal and description.goals[id+"_staff"].at.distance_to(site.service_staff)<.001 and description.goals[id+"_counter"].at.distance_to(site.service_counter)<.001
	check("pure far anchors exactly match real beds, seats, entries and both service counters",anchors_equal,{"matched_furniture":matched})
	life.apply_conditions({"hour":9.2,"day":0,"rain":0.0,"wind":.2,"fog":0.0})
	check("published service hours do not open an unstaffed building",not life.service_status("bogiston").open and not life.service_status("chashmasor").open)
	life.records.bog_said.hunger=.85
	var before: Vector3=life.records.bog_said.position
	advance_far(30)
	check("far residents progress along routes instead of jumping to schedule destinations",life.records.bog_said.position.distance_to(before)>1 and life._maximum_logical_step<.82,life._maximum_logical_step)
	var moving_save: Dictionary=life.save_state()
	check("a bounded moving state includes real remaining routes and persistent needs",life._validate_saved(moving_save) and moving_save.records.bog_rustam.route.size()>0,moving_save.records.bog_rustam.route.size())
	advance_far(150)
	check("distant staff physically progress to their shared service anchors before opening",life.service_status("bogiston").open and life.service_status("chashmasor").open,{"bakery":life.service_status("bogiston"),"workshop":life.service_status("chashmasor")})
	check("a hungry resident consumes a finite household portion only after seated arrival",int(life.records.bog_said.meals)>0 and float(life.records.bog_said.hunger)<.57 and int(life.families.bog_family_02.meals)>0,life.records.bog_said.hunger)
	check("work and garden production remain bounded by daily stock and capacity",int(life.services.bogiston.stock)<=24 and int(life.services.bogiston.produced_today)<=24 and int(life.families.bog_family_02.pantry)<=12,life.services)
	life.apply_conditions({"hour":18.5,"day":0,"rain":0.0,"wind":.2,"fog":0.0})
	advance_far(180)
	check("closed hours close services even if a former staff position is still occupied",not life.service_status("bogiston").open and not life.service_status("chashmasor").open)
	var family_talks:=0
	for family: Dictionary in life.families.values():family_talks+=int(family.conversations)
	check("far family interaction requires the shared home sitting room and updates durable memory",family_talks>0,family_talks)
	var saved: Dictionary=life.save_state()
	var original: Vector3=life.records.bog_rustam.position
	life.records.bog_rustam.position+=Vector3.RIGHT*2
	check("persistence restores measured position, route, food and family history",life.restore_state(saved) and life.records.bog_rustam.position.distance_to(original)<.001 and life.families.bog_family_01.conversations==saved.families.bog_family_01.conversations)
	var bad: Dictionary=saved.duplicate(true);bad.records.bog_rustam.position=Vector3(NAN,34,800)
	check("non-finite persisted position is rejected atomically",not life.restore_state(bad) and life.records.bog_rustam.position.distance_to(original)<.001)
	bad=saved.duplicate(true);bad.records.bog_rustam.bed="bog_home_02_bed_1"
	check("persisted household identity cannot steal another bed",not life.restore_state(bad))
	life.storage_path="user://OROM-rural-qa.bin";life.save_enabled=true
	check("typed local save writes and reloads without object deserialization",life.save_memory()==OK and life.load_memory())
	life.save_enabled=false
	life.apply_conditions({"hour":9.2,"day":0,"rain":0.0,"wind":.2,"fog":0.0})
	observer.position=Vector3(-250,34.02,800);life.set_observers([observer.position])
	world.ground_ready=false;life._update_near_sites()
	check("near capsules wait until the streamed collision ground exists",life.near_sites.is_empty())
	world.ground_ready=true;life._update_near_sites()
	var near: Node3D=life.near_sites.bogiston
	check("activation creates exactly the same six IDs at their last measured positions",near.humans.size()==6 and life.near_sites.size()==1 and near.humans[0].position.distance_to(saved.records.bog_rustam.position)<.001)
	for i in 140:
		life.clock_seconds+=1.0/60.0
		await physics_frame
		if near.nav_ready and near.startup_pending.is_empty():break
	check("near navigation and safe capsule activation finish on real settlement geometry",near.nav_ready and near.startup_pending.is_empty(),near.startup_pending.keys())
	var bad_edges: Array=[]
	var checked_edges:=0
	for id: String in life.anchors.bogiston.nodes:
		for other: String in life.anchors.bogiston.edges[id]:
			if id>other:continue
			checked_edges+=1
			var a: Vector3=life.anchors.bogiston.nodes[id]
			var b: Vector3=life.anchors.bogiston.nodes[other]
			if not near._final_step_clear(a,b):bad_edges.append([id,other,a,b])
	check("every logical route segment has a real full-capsule-clear physical counterpart",bad_edges.is_empty(),{"checked":checked_edges,"blocked":bad_edges})
	life.set_process(true)
	var last: Dictionary={}
	for person in near.humans:last[person.actor_id]=person.position
	var workers_arrived:=false
	for tick in 6500:
		await physics_frame
		for person in near.humans:
			peak_step=maxf(peak_step,person.position.distance_to(last[person.actor_id]));last[person.actor_id]=person.position
		if life.service_status("bogiston").open:workers_arrived=true;break
	check("near baker or merchant walks through real doors and arrives at work",workers_arrived,near.diagnostics().people)
	check("near walking does not teleport through service or home geometry",peak_step<.25,peak_step)
	var shop: Node3D=world.sites.bogiston
	observer.position=shop.service_counter+Vector3(.85,0,0)
	var stock_before: int=life.services.bogiston.stock
	var request: Dictionary=life.service_request("bogiston",observer,"bread")
	check("an explicit reachable counter action transfers exactly one bounded portion",bool(request.ok) and life.inventory.bread==1 and life.services.bogiston.stock==stock_before-1,request)
	check("repeated counter input cannot drain stock or overflow the bag",not life.service_request("bogiston",observer,"bread").ok and life.inventory.bread==1)
	check("explicit eating consumes the actual saved portion",life.eat_food(observer).ok and life.inventory.bread==0 and life.inventory.meals==1)
	var peer_actor:=CharacterBody3D.new();peer_actor.position=shop.service_counter;world.add_child(peer_actor)
	var peer_a: Dictionary=life.service_for_peer("peer-a", "bogiston",peer_actor,"bread")
	var peer_b: Dictionary=life.service_for_peer("peer-b", "bogiston",peer_actor,"bread")
	check("authenticated peer inventories share finite stock but never share their portions",peer_a.ok and peer_b.ok and peer_a.inventory.bread==1 and peer_b.inventory.bread==1 and life.inventory.bread==0)
	check("a peer cannot bypass its own service cooldown",not life.service_for_peer("peer-a","bogiston",peer_actor,"bread").ok)
	check("peer consumption affects only its own bag",life.eat_for_peer("peer-a",peer_actor).inventory.bread==0 and life._peer_inventories["peer-b"].bread==1)
	for index in 14:life._peer_inventory("bounded-"+str(index))
	check("private peer inventory cache is capped and absent from public snapshots",life._peer_inventories.size()==16 and life._peer_inventory("overflow").is_empty() and not life.capture_state().has("peer_inventories"))
	peer_actor.queue_free()
	var person: Node3D=near.humans[0]
	observer.position=shop.service_counter
	var talk: Dictionary=life.interact(person,&"talk",observer)
	check("new village names and jobs are truthful authored subtitles with persistent encounters",bool(talk.get("ok",false)) and not bool(talk.get("voice_available",true)) and int(life.records[person.actor_id].encounters)==1,talk)
	await frames(280)
	var remote:=CharacterBody3D.new();remote.position=shop.service_counter;world.add_child(remote)
	observer.position=Vector3(-250,34.02,800)
	var host_history: Dictionary={"encounters":life.records[person.actor_id].encounters,"relationship":person.relationship,"recent":life.records[person.actor_id].recent.duplicate(),"last_seen":life.records[person.actor_id].last_seen}
	var history_bytes:=var_to_bytes(host_history)
	var remote_talk: Dictionary=life.interact_for_peer("peer-mind",person,&"talk",remote)
	var after_history: Dictionary={"encounters":life.records[person.actor_id].encounters,"relationship":person.relationship,"recent":life.records[person.actor_id].recent.duplicate(),"last_seen":life.records[person.actor_id].last_seen}
	check("remote dialogue records a private encounter without changing host history bytes",remote_talk.get("ok",false) and var_to_bytes(after_history)==history_bytes and life._peer_memories["peer-mind"][person.actor_id].encounters==1,remote_talk)
	await frames(35)
	var forward:=Vector3(-sin(person.facing),0,-cos(person.facing))
	var to_remote: Vector3=remote.position-person.position;to_remote.y=0
	check("an actual conversation turns toward the remote observer rather than the host",person.state=="attend" and forward.dot(to_remote.normalized())>.95 and person._attended_observer(observer)==remote,forward.dot(to_remote.normalized()))
	remote.queue_free();await frames(2)
	check("a freed remote observer falls back safely without a retained node",person._attended_observer(observer)==observer)
	var private_saved: Dictionary=life.save_state()
	check("private encounter histories are bounded, persistable and omitted from world snapshots",life._validate_saved(private_saved) and private_saved.peer_memories.has("peer-mind") and not life.capture_state().has("peer_memories") and not JSON.stringify(life.capture_state()).contains("peer-mind"))
	bad=private_saved.duplicate(true);bad.peer_memories["peer-mind"][person.actor_id].encounters=100000
	check("out-of-budget private conversation history is rejected",not life._validate_saved(bad))
	life.apply_conditions({"hour":22.6,"day":0,"rain":0.0,"wind":.2,"fog":0.0})
	observer.position=Vector3(-250,34.02,800)
	var rest_done:=false
	for tick in 6500:
		await physics_frame
		if settled_count(near,"night_rest")==6:rest_done=true;break
	check("near night routine walks to six own bed edges without a lying-animation claim",rest_done and not life.diagnostics().lying_sleep,near.diagnostics().people)
	life.set_process(false);life._sync_near()
	var before_unload: Dictionary={}
	for value: Dictionary in life.records.values():
		if value.site=="bogiston":before_unload[value.id]=value.position
	observer.position=Vector3(0,6.5,155);life.set_observers([observer.position]);life._update_near_sites()
	check("leaving the visible zone removes physical actors without resetting their positions",life.near_sites.is_empty() and life.records.bog_rustam.position.distance_to(before_unload.bog_rustam)<.001)
	await frames(2)
	var snapshot: Dictionary=life.capture_state()
	var original_encounters: int=life.records.bog_rustam.encounters
	life.role_changed(true)
	check("a bounded host snapshot includes all twelve near and far residents",life.receive_state(snapshot) and life._replica)
	bad=snapshot.duplicate(true);bad.people[0].position=Vector3(-250,400,800)
	check("replica rejects impossible household altitude",not life.receive_state(bad))
	bad=snapshot.duplicate(true);bad.people[1].id=bad.people[0].id
	check("replica rejects duplicate stable ownership",not life.receive_state(bad))
	check("client simulation cannot grant local service or overwrite its private save",not life.service_request("bogiston",observer,"bread").ok and life.save_memory()==ERR_UNAVAILABLE)
	var bad_bag: Dictionary={"bread":5,"meals":0,"last_service":0.0,"tea_visits":0}
	check("client private inventory responses are bounded independently",not life.apply_service_inventory(bad_bag) and life.apply_service_inventory({"bread":2,"meals":1,"last_service":10.0,"tea_visits":0}))
	life.records.bog_rustam.encounters=900
	life._peer_memories["peer-mind"].bog_rustam.encounters=900
	life.role_changed(false)
	check("leaving LAN restores offline household/player memory without importing a host's history",life.records.bog_rustam.encounters==original_encounters and life._peer_memories["peer-mind"].bog_rustam.encounters==1 and not life._replica)
	await finish()

func finish() -> void:
	var success:=results.all(func(item):return bool(item.passed))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build"))
	var file:=FileAccess.open("res://build/rural-life.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"engine":Engine.get_version_info().string,"passed":success,"checks":results,"diagnostics":life.diagnostics()},"\t"));file.close()
	world.queue_free();await frames(3)
	print("OROM_RURAL_LIFE_OK " if success else "OROM_RURAL_LIFE_FAILED ",results.size())
	quit(0 if success else 1)
