extends SceneTree
## Same source-bound Main bank scene and exact placement digests on #30 and candidate.
## Cadence is simulated for controlled scheduler work, NOT observed FPS.
const Scene=preload("res://game/main.tscn")
const Source=preload("res://game/rural_banks.gd")
const Rural=preload("res://game/rural_layout.gd")
const Climate=preload("res://game/climate.gd")
const VIEWS:=[Vector2(420,1472.5),Vector2(420,1490.5),Vector2(420,1510.5)]
const MAX_DRAIN_FRAMES:=360

class MeasuredBank extends Source:
	var stream:Node3D
	var suspended_ground:=false
	var reach_checks:=0
	var ground_reads:=0
	var advance_us:Array[int]=[]

	func _reach_ready(index:int)->bool:
		reach_checks+=1
		return super._reach_ready(index)

	func support(at:Vector3)->bool:
		ground_reads+=1
		return not suspended_ground and stream.is_ground_ready(at)

	func _advance(at:Vector3)->void:
		var start:=Time.get_ticks_usec()
		super._advance(at)
		advance_us.append(Time.get_ticks_usec()-start)

	func pending_ground()->Dictionary:
		# This independent observer does not modify runtime state or charge
		# the timed scheduler for its extra proof probes.
		var before:=ground_reads
		var eligible:Array[int]=[]
		var no_support:Array[int]=[]
		for index:int in _wanted:
			if _active.has(index):continue
			if super._reach_ready(index):eligible.append(index)
			else:no_support.append(index)
		ground_reads=before
		eligible.sort()
		no_support.sort()
		return {"eligible":eligible,"unsupported":no_support}

	func reset_metrics()->void:
		reach_checks=0
		ground_reads=0
		advance_us.clear()

var game:Node3D
var checks:Array[Dictionary]=[]
var reports:Dictionary={}
var prof:MeasuredBank

func _initialize()->void:run.call_deferred()

func check(label:String,value:bool,detail:Variant=null)->void:
	checks.append({"label":label,"passed":value,"detail":detail})
	print(("PASS " if value else "FAIL ")+label+" "+str(detail))

func _position(xz:Vector2)->Vector3:
	return Vector3(xz.x,Rural.height(xz.x,xz.y)+.06,xz.y)

func _make_bank()->MeasuredBank:
	var node:=MeasuredBank.new()
	node.stream=game.world_stream
	game.add_child(node)
	node.setup(game.player,node.support)
	node.set_process(false)
	return node

func _record_geometry(node:MeasuredBank)->Dictionary:
	var full:Array=[]
	var keys:Array=node._active.keys()
	keys.sort()
	var reeds:=0
	var stones:=0
	var all_supported:=true
	for key:int in keys:
		var active:Dictionary=node._active[key]
		var mesh_rows:Array=[]
		for child in active.node.get_children():
			if child is MultiMeshInstance3D:
				mesh_rows.append([str(child.name),child.multimesh.instance_count,child.multimesh.use_colors,child.multimesh.use_custom_data,
					child.visibility_range_end,child.visibility_range_end_margin,child.cast_shadow,child.multimesh.mesh.get_surface_count()])
		full.append([key,active.node.position,active.reeds,active.pebbles,mesh_rows])
		reeds+=active.reeds.size()
		stones+=active.pebbles.size()
		for row:Dictionary in active.reeds+active.pebbles:
			var p:Vector3=row.transform.origin
			all_supported=all_supported and node.stream.is_ground_ready(p) and Source.placement_allowed(p,int(row.kind))
	var hash:=HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(var_to_bytes(full))
	return {"sha256":hash.finish().hex_encode(),"reach_ids":keys,"reeds":reeds,"pebbles":stones,"supported":all_supported}

func _ready_at(at:Vector3)->bool:
	game.player.global_position=at
	game.player.reset_motion()
	game._update_rural_observers()
	game.world_stream.pin_ground(at,46,5)
	for i in 540:
		await physics_frame
		if game.world_stream.is_area_ready(at,45.0):return true
	return false

func _drain(rate:int)->int:
	# Actual TerrainStream already supplies real bodies; deliberately no other
	# scene callback runs within this synchronous sampling slice.
	for i in MAX_DRAIN_FRAMES:
		prof._process(1.0/float(rate))
		if prof._job.is_empty() and prof.pending_ground().eligible.is_empty():
			return i+1
	return -1

func _rate(rate:int)->void:
	prof=_make_bank()
	var rows:Array[Dictionary]=[]
	for xz:Vector2 in VIEWS:
		var at:=_position(xz)
		var ready:=await _ready_at(at)
		check("ready, actual streamed physical creek / "+str(rate)+" Hz",ready,[xz.x,xz.y])
		var fog:Dictionary=Climate.sample(5.6)
		game.climate.elapsed_seconds=(5.6-Climate.START_HOUR)*Climate.SECONDS_PER_HOUR
		game._update_climate(0)
		prof.update_climate(fog)
		prof._reconcile(at)
		prof.reset_metrics()
		var frames:=_drain(rate)
		var geom:=_record_geometry(prof)
		var stats:Dictionary=prof.diagnostics()
		var pending:=prof.pending_ground()
		var us:=0
		for n in prof.advance_us:us+=n
		var report:=geom.duplicate()
		report.merge({"xz":[xz.x,xz.y],"clock_rate":rate,"advance_usec":us,"raw_advance_usec":prof.advance_us.duplicate(),
			"scheduler_steps_cumulative":stats.steps,"scheduler_frames":frames,"reach_checks":prof.reach_checks,"ground_reads":prof.ground_reads,
			"fog_density":game.atmosphere.env.fog_density,"active_reaches":stats.active_reaches,"visible_count":stats.instances,"eligible_pending":pending.eligible,"unsupported_pending":pending.unsupported})
		rows.append(report)
		check("native decor finished with original supported plant/stone budgets",
			frames>0 and pending.eligible.is_empty() and prof._job.is_empty() and geom.supported and stats.active_reaches in range(3,Source.MAX_REACHES+1) and geom.reeds>15 and geom.pebbles>15 and
			stats.instances==geom.reeds+geom.pebbles and stats.instances<=Source.MAX_REACHES*Source.CANDIDATES and
			prof.find_children("*","CollisionObject3D",true,false).is_empty() and game.atmosphere.env.fog_density>.005,
			{"xz":report.xz,"reaches":stats.active_reaches,"instances":stats.instances,"frames":frames,"unsupported_frontier":pending.unsupported,"sha":geom.sha256})
	reports[str(rate)]=rows
	var old_refs:Array[WeakRef]=[]
	for visual in prof.find_children("*","MultiMeshInstance3D",true,false):old_refs.append(weakref(visual.multimesh))
	prof.clear()
	prof.queue_free()
	for i in 12:
		await physics_frame
		await process_frame
		if old_refs.all(func(w):return w.get_ref()==null):break
	check("ordinary clear retires all real batches after deferred free",
		not old_refs.is_empty() and old_refs.all(func(w):return w.get_ref()==null),
		{"batch_refs":old_refs.size(),"still_live":old_refs.filter(func(w):return w.get_ref()!=null).size()})

func _loss_then_return()->void:
	prof=_make_bank()
	var at:=_position(VIEWS[0])
	var physical:=await _ready_at(at)
	prof._reconcile(at)
	prof._advance(at)
	var seeded:=not prof._job.is_empty() and prof._active.is_empty()
	var live_cursor:=int(prof._job.get("cursor",-1))
	# After the prior frame's success, emulate a streamed support loss at the
	# provider boundary; the still-present real terrain is not modified.
	prof.suspended_ground=true
	prof._advance(at)
	check("next synchronous call observes lost collision and cancels partial reach",
		physical and seeded and live_cursor>=0 and prof._job.is_empty() and prof._active.is_empty() and prof.diagnostics().cancelled==1)
	prof.suspended_ground=false
	var frames:=_drain(20)
	var geom:=_record_geometry(prof)
	check("restored support recreates the exact same settled plant/stone records",
		frames>0 and geom.supported and geom.sha256==reports["20"][0].sha256,geom)
	prof.clear()
	# Real child-attachment signal re-enters provider state before another step.
	prof.child_entered_tree.connect(func(_child):prof.suspended_ground=true,CONNECT_ONE_SHOT)
	prof._reconcile(at)
	for i in MAX_DRAIN_FRAMES:
		prof._advance(at)
		if prof.suspended_ground:break
	check("attachment signal invalidates support before any second reach starts",
		prof.suspended_ground and prof._active.size()==1 and prof._job.is_empty(),prof.diagnostics())
	prof.queue_free()
	await process_frame

func run()->void:
	root.size=Vector2i(1280,720)
	game=Scene.instantiate()
	game.inspection=true
	root.add_child(game)
	game.player.set_physics_process(false)
	game.frame_sampling_active=false
	var original:Node3D=game.rural_banks
	original.clear()
	original.set_process(false)
	await _rate(20)
	await _rate(60)
	await _loss_then_return()
	var same:=true
	for i in VIEWS.size():
		same=same and reports["20"][i].sha256==reports["60"][i].sha256
	check("both fixed scheduling rates settle to identical immutable decoration",same)
	game.soundscape.shutdown()
	var deadline:=Time.get_ticks_msec()+1800
	while not game.soundscape.playbacks_retired() and Time.get_ticks_msec()<deadline:await process_frame
	game.queue_free()
	for i in 12:await physics_frame
	var ok:=checks.all(func(row):return row.passed)
	var out:=FileAccess.open("res://build/rural-bank-readiness-profile.json",FileAccess.WRITE)
	out.store_string(JSON.stringify({"passed":ok,"checks":checks,"rows":reports,"engine":Engine.get_version_info().string,
		"renderer":RenderingServer.get_current_rendering_method(),"scope":"Headless source-bound work, budget and geometry; no pixel/render/FPS result."},"\t"))
	out.close()
	print("OROM_BANK_READINESS_"+("OK" if ok else "FAIL")+" checks="+str(checks.size()))
	quit(0 if ok else 1)
