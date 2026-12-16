extends SceneTree
## File-backed v2 checkpoint recovery with assembled Main and native collision.
## Heights from the exact source16 Rural.height at physical 2 m vertices
## (1cefb799ad4b6519b02ead0aded31d546c5cdf31), not candidate heights.
const Scene = preload("res://game/main.tscn")
const Layout = preload("res://game/rural_layout.gd")
const Save = preload("res://game/world_save.gd")
const PATH := "user://lr042-ridge-test.save"
const CUT := Vector3(484,175.0212856,1868)
const FILL := Vector3(144,97.771745,1958)
const BENCH := Vector3(122,95.3501891,1946)
var game: Node3D
var checks: Array[Dictionary] = []

func _initialize() -> void:
	_run.call_deferred()

func check(label:String,ok:bool,detail:Variant=null) -> void:
	checks.append({"test":label,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))

func frames(n:int) -> void:
	for i in n:await physics_frame

func restore_file(state:Dictionary,label:String) -> bool:
	var save:Node=game.world_save
	var wrote:=Save.write_file(PATH,state)
	var bytes:=FileAccess.get_file_as_bytes(PATH)
	var data:=Save.read_file(PATH)
	var snapshot:=data.duplicate(true)
	var count:int=save.restores
	game.player.set_physics_process(false) # sample the restore transform before gravity
	var accepted:bool=wrote==OK and save.restore_state(data)
	var deadline:=Time.get_ticks_msec()+25000
	while accepted and not save._pending.is_empty() and Time.get_ticks_msec()<deadline:
		await process_frame
	var done:bool=accepted and save.restores==count+1 and save._pending.is_empty() and game.world_stream.is_area_ready(game.player.global_position,6)
	check(label+" ground ready, input and disk unchanged",done and data==snapshot and bytes==FileAccess.get_file_as_bytes(PATH),save.diagnostics())
	game.player.set_physics_process(true)
	return done

func sample(at:Vector3,parked:Vector3,label:String) -> void:
	var state:Dictionary=game.world_save.capture_state()
	state.erase("ridge_revision") # source16 has no revision key
	state.player.position=at+Vector3.UP*.015
	state.player.first_person=true
	state.player.yaw=.45
	var stored:=Transform3D(Basis(Vector3.UP,.35),parked+Vector3.UP*.66)
	state.cars[0].transform=stored
	state.cars[0].doors[1]=true
	state.cars[3].access=true
	if not await restore_file(state,label):return
	var first:Vector3=game.player.global_position
	var car:RigidBody3D=game.products.fleet[0]
	var car_gap:float=car.global_position.y-Layout.height(parked.x,parked.z)
	var ground:=Layout.height(at.x,at.z)
	var gap:float=first.y-ground
	check(label+" old surface remaps at same XZ",absf(gap-.075)<.02 and Vector2(first.x-at.x,first.z-at.z).length()<.01,{"old_y_m":at.y,"new_y_m":ground,"feet_gap_m":gap})
	check(label+" reset anchor and view",game.player.last_safe_position.distance_to(first)<.02 and game.player.first_person and absf(game.player.yaw-.45)<.001)
	check(label+" offscreen car preserves clearance, orientation, loan and door",absf(car_gap-.66)<.002 and car.global_basis.is_equal_approx(stored.basis) and car.doors[1].is_open and game.products.fleet[3].guest_access and car.freeze,car_gap)
	await frames(24)
	var now:Vector3=game.player.global_position
	var ray:=PhysicsRayQueryParameters3D.create(now+Vector3.UP*.22,now-Vector3.UP*.42,1)
	var hit:=game.get_world_3d().direct_space_state.intersect_ray(ray)
	check(label+" capsule settles on real terrain without falling",game.player.is_on_floor() and not hit.is_empty() and absf(now.y-hit.position.y)<.075 and absf(now.y-ground)<.12,{"at":now,"floor":game.player.is_on_floor()})
	var fresh:Dictionary=game.world_save.capture_state()
	if not await restore_file(fresh,label+" current-save revisit"):return
	check(label+" no second displacement",game.player.global_position.distance_to(now+Vector3.UP*.06)<.02 and car.global_transform.is_equal_approx(fresh.cars[0].transform))

func _run() -> void:
	game=Scene.instantiate()
	game.inspection=true
	root.add_child(game)
	game.frame_sampling_active=false
	game.rural_life.delivery.enabled=false
	game.world_save.enabled=false
	await frames(12)
	var old:Dictionary=game.world_save.capture_state()
	old.erase("ridge_revision")
	var untouched:Vector3=old.player.position
	if await restore_file(old,"original lakeshore"):
		check("original lakeshore keeps v2 offset and heading",game.player.global_position.distance_to(untouched+Vector3.UP*.06)<.002 and is_equal_approx(game.player.yaw,float(old.player.yaw)))
	var seat:Vector3=game.settlement.homes[0].seats[1].feet
	for profile in [{"name":"interior seat feet","at":seat},{"name":"lake swimmer","at":Vector3(0,-1.03,-14)},{"name":"unchanged ridge clearing","at":Vector3(380,142.25238,1900)}]:
		var kept:=old.duplicate(true)
		kept.player.position=profile.at
		if await restore_file(kept,profile.name):
			check(profile.name+" retains the complete v2 pose",game.player.global_position.distance_to(profile.at+Vector3.UP*.06)<.002,game.player.global_position)
	await sample(FILL,CUT,"raised lane")
	await sample(CUT,FILL,"lowered lane")
	# This coordinate is inside the far half of a terrain quad. The source16
	# corner samples are 98.0084456, 97.8586791, 98.1008003 m, weights 1:1:2.
	var triangle:=old.duplicate(true)
	triangle.player.position=Vector3(145.5,98.017181325+.015,1959.5)
	if await restore_file(triangle,"off-grid triangle"):
		var probe:=Vector3(145.5,112,1959.5)
		var query:=PhysicsRayQueryParameters3D.create(probe+Vector3.UP*2,probe-Vector3.UP*2,1)
		var hit:=game.get_world_3d().direct_space_state.intersect_ray(query)
		check("physical triangle, not analytic sample, determines clearance",not hit.is_empty() and absf(game.player.global_position.y-hit.position.y-.075)<.002,game.player.global_position)
	var now:=old.duplicate(true)
	now.player.position=Vector3(FILL.x,Layout.height(FILL.x,FILL.z)+.01,FILL.z)
	now.cars[0].transform=Transform3D(Basis.IDENTITY,Vector3(CUT.x,Layout.height(CUT.x,CUT.z)+.66,CUT.z))
	if await restore_file(now,"already graded unmarked save"):
		check("no double correction for unmarked pre-release ground poses",game.player.global_position.distance_to(now.player.position+Vector3.UP*.06)<.002 and game.products.fleet[0].global_transform.is_equal_approx(now.cars[0].transform))
	var bench:Dictionary=old.duplicate(true)
	bench.erase("ridge_revision")
	bench.player.position=BENCH+Vector3.UP*.01
	if await restore_file(bench,"future bench"):
		await frames(36)
		var at:Vector3=game.player.global_position
		var gap:=at.y-Layout.height(at.x,at.z)
		var moved:=Vector2(at.x-BENCH.x,at.z-BENCH.z).length()
		check("source16 player clears the new bench on the same stop pad",game.player.is_on_floor() and absf(gap)<.08 and moved>.5 and moved<6,{"gap_m":gap,"xz_m":moved})
	var parked:Dictionary=old.duplicate(true)
	parked.cars[0].transform=Transform3D(Basis.IDENTITY,BENCH+Vector3.UP*.66)
	if await restore_file(parked,"distant parked vehicle at new bench"):
		var pos:Vector3=game.products.fleet[0].global_position
		var offset:=Vector2(pos.x-BENCH.x,pos.z-BENCH.z).length()
		check("vehicle clears the new stop without resetting to beach",absf(pos.y-Layout.height(pos.x,pos.z)-.66)<.02 and offset>2.9 and offset<=8.01,pos)
	var malformed:=old.duplicate(true)
	malformed.ridge_revision="1"
	check("an invalid migration marker is rejected before restore",not game.world_save.restore_state(malformed) and game.world_save._pending.is_empty())
	# Force only the clock, not readiness, to reproduce a timed-out remote
	# restore before its first streamed cell exists. Use the QA file only.
	var save:Node=game.world_save
	save.path=PATH
	var distant:=old.duplicate(true)
	distant.player.position=Vector3(-566,Layout.height(-566,1112),1112)
	var original:=FileAccess.get_file_as_bytes(PATH)
	save.enabled=true
	var waiting:bool=save.restore_state(distant)
	save._restore_deadline=0
	save._process(0.0)
	var blocked:bool=save.save_now()==ERR_UNAVAILABLE
	check("timeout prevents pause/autosave data loss",waiting and save.last_error=="ground_restore_timeout" and blocked and FileAccess.get_file_as_bytes(PATH)==original,save.diagnostics())
	if await restore_file(old,"retry after timeout"):
		check("successful retry permits a fresh atomic checkpoint",save.save_now()==OK and not Save.read_file(PATH+".bak").is_empty())
	save.enabled=false
	game.soundscape.shutdown()
	var deadline:=Time.get_ticks_msec()+1800
	while not game.soundscape.playbacks_retired() and Time.get_ticks_msec()<deadline:await process_frame
	var passed:=checks.all(func(item):return item.passed)
	game.queue_free()
	await frames(12)
	var report:=FileAccess.open("res://build/ridge-save.json",FileAccess.WRITE)
	report.store_string(JSON.stringify({"passed":passed,"checks":checks,"engine":Engine.get_version_info().string},"\t"))
	report.close()
	print("OROM_RIDGE_SAVE_"+("OK" if passed else "FAIL")+" checks="+str(checks.size()))
	quit(0 if passed else 1)
