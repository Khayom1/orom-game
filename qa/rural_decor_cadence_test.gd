extends "res://qa/rural_decor_test.gd"
## Real native RuralWorld callbacks under disclosed wall-clock scheduling pressure.
## No render, terrain worker, Android, or FPS claim. Terrain is omitted so that
## the hosted village's observed decor blocker can be measured independently.
const Layout=preload("res://game/rural_layout.gd")
const Shoreline=preload("res://game/shore.gd")
const SOURCES=["game/rural_world.gd","game/rural_layout.gd","game/settlement.gd","game/nature.gd","qa/rural_decor_test.gd","qa/rural_decor_cadence_test.gd"]
const REQUIRED={"coast":[Vector2i(2,0),Vector2i(2,1)],
	"bogiston":[Vector2i(-6,10),Vector2i(-5,10),Vector2i(-4,10),Vector2i(-3,10),
		Vector2i(-6,11),Vector2i(-5,11),Vector2i(-4,11),Vector2i(-3,11),
		Vector2i(-6,12),Vector2i(-5,12),Vector2i(-4,12),Vector2i(-3,12),
		Vector2i(-6,13),Vector2i(-5,13),Vector2i(-4,13),Vector2i(-3,13)]}
var cases:Array[Dictionary]=[]
var expected_cadence:=5

func source_hashes()->Dictionary:
	var result:Dictionary={}
	for path:String in SOURCES:result[path]=FileAccess.get_sha256("res://"+path)
	for path:String in ["game/rural_decor_plan.gd","game/rural_decor_worker.gd"]:
		if FileAccess.file_exists("res://"+path):result[path]=FileAccess.get_sha256("res://"+path)
	return result

func run()->void:
	var source_before:=source_hashes()
	check(source_before.values().all(func(sha):return str(sha).length()==64),"All observed source files are hash-bound")
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--cadence="):expected_cadence=int(arg.get_slice("=",1))
	if expected_cadence not in [0,2,5]:
		push_error("Supported diagnostic cadences are 0 (uncapped reference), 2 or 5 Hz")
		quit(2);return
	Engine.max_fps=0
	scene=Node3D.new();root.add_child(scene)
	player=CharacterBody3D.new();scene.add_child(player)
	player.global_position=Vector3(64,Shoreline.height(64,38)+1.38,38)
	var climate:=Climate.new()
	world=World.new();scene.add_child(world);world.setup(player,climate,null)
	var coast_ok:=await observe_case("coast",player.global_position,0)
	if coast_ok:
		var target:=Vector3(-250,Layout.height(-250,760),760)
		await observe_case("bogiston",target,expected_cadence)
	Engine.max_fps=0
	check(cases.size()==2,"Both canonical regions were observed")
	var owned:Array[WeakRef]=[]
	for node in world._decor.values():owned.append(weakref(node))
	for mm:MultiMeshInstance3D in world.find_children("*","MultiMeshInstance3D",true,false):
		if mm.multimesh!=null:owned.append(weakref(mm.multimesh))
	scene.queue_free()
	await frame();await frame()
	check(owned.all(func(item):return item.get_ref()==null),"Decor nodes and native buffers retired")
	var source_after:=source_hashes()
	check(source_before==source_after,"No observed source changes during the fixture")
	var passed:=checks.all(func(row):return row.passed)
	var report:={"schema":"orom-rural-decor-cadence-v1","passed":passed,"requested_hz":expected_cadence,
		"cases":cases,"checks":checks,"engine":Engine.get_version_info(),"display":DisplayServer.get_name(),
		"source_before":source_before,"source_after":source_after,"elapsed_wall_ms":Time.get_ticks_msec()-started,
		"scope":"Native actual RuralWorld process scheduling with no terrain worker/renderer; wall cadence deliberately capped only after the coast control; no device or GPU FPS."}
	DirAccess.make_dir_recursive_absolute("res://build")
	var file:=FileAccess.open("res://build/rural-decor-cadence-"+str(expected_cadence)+".json",FileAccess.WRITE)
	if file==null:quit(3);return
	file.store_string(JSON.stringify(report,"  "));file.close()
	print("OROM_RURAL_DECOR_CADENCE_OK" if passed else "OROM_RURAL_DECOR_CADENCE_FAILED")
	quit(0 if passed else 1)

func projected_keys()->Array:
	var positions:Array=world._decor.keys()
	positions.sort_custom(func(a,b):return a.y<b.y if a.y!=b.y else a.x<b.x)
	return positions

func read_cell(key:Vector2i)->Dictionary:
	var node:Node3D=world._decor[key]
	# Existing stock QA fingerprint includes quantized native transforms, LOD
	# & colliders. Also bind the exact native transform and body bytes here.
	var exact:Array=[key,node.transform]
	var colliders:=0
	var native_probe_ok:=true
	for child:Node in node.get_children():
		if child is MultiMeshInstance3D:
			var transforms:Array[Transform3D]=[]
			for index in child.multimesh.instance_count:
				transforms.append(child.multimesh.get_instance_transform(index))
			exact.append([String(child.name),child.transform,child.multimesh.transform_format,
				child.multimesh.instance_count,transforms,child.visibility_range_begin,
				child.visibility_range_end,child.visibility_range_begin_margin,
				child.visibility_range_end_margin,child.cast_shadow])
		if child is StaticBody3D:
			var body:StaticBody3D=child
			var shapes:Array=[]
			for shape:CollisionShape3D in body.get_children():
				if not shape.shape is BoxShape3D:
					native_probe_ok=false
					continue
				shapes.append([shape.transform,shape.shape.size,shape.disabled])
				colliders+=1
			exact.append(["StaticBody3D",body.transform,body.collision_layer,body.collision_mask,shapes])
			if not shapes.is_empty():
				var first:CollisionShape3D=body.get_child(0)
				var center:=first.global_position
				var ray:=PhysicsRayQueryParameters3D.create(center+Vector3.UP*2.0,center+Vector3.UP,body.collision_layer)
				var reply:=world.get_world_3d().direct_space_state.intersect_ray(ray)
				native_probe_ok=native_probe_ok and not reply.is_empty() and reply.collider==body and absf(reply.position.y-center.y-1.5)<.001
	var digest:=HashingContext.new();digest.start(HashingContext.HASH_SHA256);digest.update(var_to_bytes(exact))
	return {"key":[key.x,key.y],"stock_fingerprint":fingerprint(node),"native_sha256":digest.finish().hex_encode(),
		"colliders":colliders,"native_ray_ok":native_probe_ok}

func safe_pending()->bool:
	var job:Dictionary=world._decor_job
	if job.is_empty():return true
	var node:Variant=job.get("node")
	var key:Variant=job.get("key")
	# Async coordinate planning can precede any main-thread Node allocation.
	return not world._decor.has(key) and (not is_instance_valid(node) or not node.is_inside_tree())

func observe_case(label:String,at:Vector3,cap:int)->bool:
	Engine.max_fps=cap
	player.global_position=at
	var observers:Array[Vector3]=[at]
	world.set_observers(observers)
	var begin:=Time.get_ticks_msec()
	var previous:=begin
	var stable_since:=-1
	var p50:=0
	var ready:=false
	var finite_slots:=true
	var frames:=0
	var intervals:Array[int]=[]
	var witness:Array[Dictionary]=[]
	var next_sample:=0
	var last_state:Dictionary={}
	while Time.get_ticks_msec()-begin<90000:
		await process_frame
		var now:=Time.get_ticks_msec()
		var elapsed:=now-begin
		if cap>0 and frames>0:intervals.append(now-previous)
		frames+=1;previous=now
		var state:Dictionary=world.diagnostics()
		last_state=state
		finite_slots=finite_slots and safe_pending() and world._decor.size()+(0 if world._decor_job.is_empty() else 1)<=96
		var conditions:bool=not state.decor_pending and state.sites_building.is_empty() and projected_keys()==REQUIRED[label]
		if not conditions:stable_since=-1
		elif stable_since<0:stable_since=now
		if elapsed>=next_sample:
			var j:Dictionary=world._decor_job
			var worker_fields:Dictionary={}
			for key in state:
				if str(key).begins_with("decor_worker_"):
					var value:Variant=state[key]
					if value is int or value is float or value is bool:worker_fields[key]=value
			witness.append({"wall_ms":elapsed,"observed_frame":frames,"cells":state.decor_cells,"pending":state.decor_pending,
				"stage":str(j.get("stage","")),"cursor":int(j.get("cursor",0)),"site_count":state.sites_loaded.size(),"worker":worker_fields})
			next_sample=elapsed+1000
		if elapsed<=90000 and conditions and now-stable_since>=1500:
			ready=true
			break
	var wall:=Time.get_ticks_msec()-begin
	var original_intervals:=intervals.duplicate()
	intervals.sort()
	if not intervals.is_empty():p50=intervals[int(intervals.size()/2)]
	var cadence_real:=cap==0 or (frames>=5 and p50>=floori(850.0/cap) and p50<=ceili(1350.0/cap))
	await physics_frame
	var cells:Array[Dictionary]=[]
	for key:Vector2i in projected_keys():cells.append(read_cell(key))
	var counts:=0
	for cell in cells:counts+=int(cell.colliders)
	var row:={"label":label,"pos":[at.x,at.y,at.z],"requested_hz":cap,"actual_callback_p50_ms":p50,"wall_ms":wall,
		"poll_count":frames,"poll_intervals_ms":original_intervals,"ready":ready,"slots_protected":finite_slots,
		"site_ids":last_state.get("sites_loaded",[]),"decor_state":last_state,"witness":witness,"cells":cells}
	cases.append(row)
	check(cadence_real,label+" real process cadence recorded",p50)
	check(finite_slots,label+" no visible/wrongly collidable partial cell or overflow")
	check(ready and wall<=90000,label+" exact retained cells and settlement achieve1500ms stability inside90s",{"wall_ms":wall,"cells":cells.size()})
	check(cells.all(func(cell):return cell.native_ray_ok) and (label=="coast" or counts>0),label+" retained native tree collision probes",counts)
	if label=="bogiston":check(row.site_ids==["bogiston"],"Exact Bogiston site retained",row.site_ids)
	return ready
