extends SceneTree
## Exact same production Main scene, function loop and profiler subclass run on both trees.
## --legacy only changes the expected structural probe count, not the scenarios or timings.
const MainScene=preload("res://game/main.tscn")
const Interaction=preload("res://game/interaction.gd")
const Rural=preload("res://game/rural_layout.gd")
const BATCHES:=7
const SCANS:=300
const WARMUP:=30

class Meter extends Interaction:
	var probes:=0
	func _seat_available(seat:Node3D)->bool:
		probes+=1
		return super._seat_available(seat)

class LoadActor extends Node3D:
	var has_seat:=false
	var seat_position:=Vector3.ZERO
	var state:=&"idle"

var game:Node3D
var meter:Meter
var legacy:=false
var report:Dictionary={}
var checks:Array[Dictionary]=[]
var _aim:=Vector3.ZERO

func _initialize()->void: _run.call_deferred()

func check(label:String,passed:bool,detail:Variant=null)->void:
	checks.append({"label":label,"passed":passed,"detail":detail})
	print(("PASS " if passed else "FAIL ")+label+" "+str(detail))

func _ticks(n:int)->void:
	for i in n:await physics_frame

func _cpu_ticks()->int:
	# Linux user + system ticks, coarse process CPU, not a wall clock or Android timing.
	var line:=FileAccess.get_file_as_string("/proc/self/stat")
	var words:=line.substr(line.rfind(")")+2).split(" ",false)
	return int(words[11])+int(words[12]) if words.size()>12 else -1

func _identity(n:Node)->String:
	if n==null:return ""
	var who:Variant=n.get("actor_id")
	if who!=null:return str(who)
	if n.is_in_group("orom_seat") and n.has_meta("settlement_seat"):return str(n.name)
	return str(n.get_path())

func _inventory()->Array[String]:
	var res:Array[String]=[]
	for human in get_nodes_in_group("orom_human"):
		if human is CharacterBody3D:res.append(_identity(human)+"|"+str(human.collision_layer)+"|"+str(human.collision_mask))
	res.sort()
	return res

func _pose(at:Vector3,aim:Vector3)->void:
	_aim=aim
	game.player.global_position=at
	game.player.velocity=Vector3.ZERO
	game.player.first_person=true
	var eye:=at+Vector3.UP*1.56
	var direction:=aim-eye
	game.player.yaw=atan2(-direction.x,-direction.z)
	game.player.pitch=atan2(direction.y,Vector2(direction.x,direction.z).length())
	# Rendering is headless; set the ordinary gameplay camera view, not a fake ray.
	game.camera.global_position=eye
	game.camera.look_at(aim)

func _scan(label:String,verbose:=true)->Dictionary:
	for i in WARMUP:meter.refresh_context()
	var objs:=get_nodes_in_group("orom_seat").filter(func(s):return s.is_visible_in_tree())
	var initial:=_inventory()
	var want:=[str(meter.action),_identity(meter.target),game.controls.context_label]
	var durations:Array[int]=[]
	var cpu:Array[int]=[]
	var probe_samples:Array[int]=[]
	var stable:=true
	for i in BATCHES:
		meter.probes=0
		var cpu_before:=_cpu_ticks()
		var started:=Time.get_ticks_usec()
		for j in SCANS:
			meter.refresh_context()
		durations.append(Time.get_ticks_usec()-started)
		cpu.append(_cpu_ticks()-cpu_before if cpu_before>=0 else -1)
		probe_samples.append(meter.probes)
		stable=stable and [str(meter.action),_identity(meter.target),game.controls.context_label]==want
	var sorted:=durations.duplicate()
	sorted.sort()
	var row:={"seats":objs.size(),"human_group":get_nodes_in_group("orom_human").size(),"real_people":initial,
		"result":want,"wall_us":durations,"process_cpu_ticks":cpu,"seat_probes":probe_samples,
		"median_us_per_scan":float(sorted[sorted.size()>>1])/SCANS}
	report[label]=row
	if verbose:print("SEAT_SCAN "+label+" "+JSON.stringify(row))
	check(label+" preserves view result, real identities and collision masks",stable and initial==_inventory(),want)
	return row

func _find_pair(site:Node3D)->Array:
	# Use the actual yard markers. Only camera/observer are positioned for the test.
	var seats:Array[Node]=[]
	for n in get_nodes_in_group("orom_seat"):
		if site.is_ancestor_of(n) and str(n.get_meta("id",n.name)).contains("tea_yard"):
			seats.append(n)
	for first in seats:
		var a:Vector3=first.global_position
		for second in seats:
			if first==second or a.distance_to(second.global_position)>1.35:continue
			var b:Vector3=second.global_position
			for offset in [Vector3(.03,0,.82),Vector3(.07,0,-.82),Vector3(-.08,0,1.03),Vector3(-.12,0,-1.04)]:
				var center:=a.lerp(b,.5)
				var at:Vector3=center+offset
				_pose(at,center+Vector3.UP*.25)
				meter.refresh_context()
				if meter.action==&"sit" and meter.target in [first,second] \
						and meter._visible_reachable(first,1.95)>=0 and meter._visible_reachable(second,1.95)>=0 \
						and meter._seat_available(first) and meter._seat_available(second):
					return [meter.target,second if meter.target==first else first]
	return []

func _run()->void:
	legacy="--legacy" in OS.get_cmdline_user_args()
	root.size=Vector2i(1280,720)
	Engine.max_fps=0
	game=MainScene.instantiate()
	game.inspection=true
	root.add_child(game)
	game.frame_sampling_active=false
	game.interaction.set_physics_process(false)
	game.player.set_physics_process(false)
	meter=Meter.new()
	game.add_child(meter)
	meter.set_physics_process(false)
	meter.player=game.player
	meter.controls=game.controls
	meter.actor_available=game.interaction.actor_available
	meter.item_available=game.interaction.item_available
	await _ticks(65)
	var at:=Vector3(-250.0,Rural.height(-250,800)+.04,800.0)
	_pose(at,at+Vector3(0,1.56,8))
	game.world_stream.pin_ground(at,28,15)
	var site:Node3D
	var near:Node3D
	for i in 510:
		await physics_frame
		site=game.rural_world.sites.get("bogiston")
		near=game.rural_life.near_sites.get("bogiston")
		if site!=null and near!=null and near.nav_ready and near.startup_pending.is_empty():break
	check("physical Bogiston houses, terrain and named villagers loaded in actual Main",
		site!=null and near!=null and near.nav_ready and near.startup_pending.is_empty() and near.humans.size()==6 \
			and game.world_stream.is_ground_ready(at),_inventory())
	if site==null or near==null or near.humans.is_empty():
		await _done();return
	_pose(at,at+Vector3(0,1.56,8))
	var original:=_scan("bogiston_plaza")
	check("real plaza stock work versus reduction with no target change",
		original.real_people.size()>=12 and original.seats>=40 and original.result[0]!=&"sit" and
		original.seat_probes.all(func(n):return n==SCANS*original.seats if legacy else n==0),original.seat_probes)
	# Same real Main/streamed villagers beneath an explicit synthetic growth load.
	var stress:=Node3D.new();stress.name="ProfileOnly";game.add_child(stress)
	for i in 72:
		var seat:=Marker3D.new()
		seat.position=at+Vector3(11+float(i%8),0,35+float(i/8))
		seat.add_to_group("orom_seat");stress.add_child(seat)
	for i in 20:
		var human:=LoadActor.new()
		human.position=at+Vector3(12+float(i%5),0,42+float(i/5))
		human.add_to_group("orom_human");stress.add_child(human)
	var crowded:=_scan("bogiston_plaza_growth_fixture")
	check("72 named-capacity test seats and 20 synthetic distant claims increase pressure, not shipped population",
		crowded.seats==original.seats+72 and crowded.human_group==original.human_group+20 \
		and crowded.real_people==original.real_people and crowded.result==original.result and
		crowded.seat_probes.all(func(n):return n==SCANS*crowded.seats if legacy else n==0),crowded.seat_probes)
	game.remove_child(stress)
	stress.free()
	var pair:=_find_pair(site)
	check("two real unreserved yard seats offer selection from one gameplay view",pair.size()==2)
	if pair.size()==2:
		var primary:Node3D=pair[0]
		var fallback:Node3D=pair[1]
		var view:=_aim
		game.player.set_physics_process(true)
		await _ticks(20)
		game.player.set_physics_process(false)
		_pose(game.player.global_position,view)
		check("ordinary physical standing support under the gameplay observer",game.player.is_on_floor())
		var face:=_scan("bogiston_yard_two_seats")
		check("view selects the same best authored seat; no distant occupancy checks on candidate",
			face.result[0]==&"sit" and face.result[1]==_identity(primary) and
			face.seat_probes.all(func(n):return n>SCANS*2 if legacy else n>0 and n<=SCANS*2),face.seat_probes)
		var human:CharacterBody3D=near.humans[0]
		var original_claim:=bool(human.get("has_seat"))
		var original_position:Vector3=human.seat_position
		human.has_seat=true
		human.seat_position=primary.global_position
		meter.refresh_context()
		check("named existing villager's reservation blocks best seat and falls through to reachable next seat",meter.action==&"sit" and meter.target==fallback,_identity(meter.target))
		human.has_seat=original_claim
		human.seat_position=original_position
		meter.refresh_context()
		check("removed live reservation resumes original first choice",meter.target==primary)
		# Claim arrives after the context hint; the execution refresh must recheck it.
		human.has_seat=true
		human.seat_position=primary.global_position
		var was:=primary.global_position
		var change:bool=meter.execute(&"sit")
		check("normal sit revalidates changed reservation and never sits on newly claimed marker",
			change and game.player.sitting and game.player.global_position.distance_to(fallback.global_position)<.02 and game.player.global_position.distance_to(was)>.50)
		check("ordinary stand still uses the existing action",meter.execute(&"stand") and not game.player.sitting)
		human.seat_position=original_position
		human.has_seat=original_claim
	await _done()

func _done()->void:
	var passed:=checks.all(func(item):return item.passed)
	var f:=FileAccess.open("res://build/seat-context-profile.json",FileAccess.WRITE)
	f.store_string(JSON.stringify({"passed":passed,"checks":checks,"benchmarks":report,"samples_per_batch":SCANS,
		"warmup":WARMUP,"batches":BATCHES,"engine":Engine.get_version_info().string,"legacy":legacy},"\t"))
	f.close()
	game.soundscape.shutdown()
	var deadline:=Time.get_ticks_msec()+1800
	while not game.soundscape.playbacks_retired() and Time.get_ticks_msec()<deadline:await process_frame
	game.queue_free()
	await _ticks(12)
	print("OROM_SEAT_CONTEXT_"+("OK" if passed else "FAIL")+" checks="+str(checks.size()))
	quit(0 if passed else 1)
