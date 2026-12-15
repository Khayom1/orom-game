extends SceneTree
## Actual worker/SceneTree/physics tests. No Android device performance claim.
const Stream=preload("res://game/world_stream.gd")
const Rural=preload("res://game/rural_layout.gd")
const Shore=preload("res://game/shore.gd")
const Bridge=preload("res://game/rural_bridge.gd")
var checks:Array[Dictionary]=[]
var world:Node3D
var stream:Node3D
var actor:CharacterBody3D
var premature_ready:=false
var notices:=0
var samples:Array[Dictionary]=[]
var began:=0

func _initialize() -> void:run.call_deferred()

func check(label:String,passed:bool,detail:Variant="") -> void:
	checks.append({"test":label,"passed":passed,"detail":detail})
	print(("PASS " if passed else "FAIL ")+label+" "+str(detail))

func frames(count:int) -> void:
	for i in count:await physics_frame

func wait_for(predicate:Callable,seconds:=12.0) -> bool:
	var deadline:=Time.get_ticks_msec()+int(seconds*1000)
	while Time.get_ticks_msec()<deadline:
		if predicate.call():return true
		await process_frame
	return bool(predicate.call())

func quiet() -> bool:
	var state:Dictionary=stream.diagnostics()
	return state.queued_cells==0 and state.queued_unloads==0 and not state.worker_active and not state.finalizing and not state.backdrop_pending

func ray(at:Vector3) -> Dictionary:
	var point:=Vector3(at.x,Rural.height(at.x,at.z),at.z)
	return world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(point+Vector3.UP*6,point-Vector3.UP*6,1))

func on_chunk(cell:Vector2i,physical:bool) -> void:
	if not physical:return
	notices+=1
	var parts:Array[Rect2]=Stream.MeshBuilder.parts(stream._cell_rect(cell))
	if parts.is_empty():return
	var at:=parts[0].get_center()
	premature_ready=premature_ready or stream.is_ground_ready(Vector3(at.x,0,at.y))

func record(label:String) -> void:
	var value:Dictionary=stream.diagnostics()
	value.label=label
	value.static_memory=Performance.get_monitor(Performance.MEMORY_STATIC)
	value.wall_seconds=(Time.get_ticks_msec()-began)/1000.0
	samples.append(value)

func run() -> void:
	Engine.max_fps=120
	began=Time.get_ticks_msec()
	world=Node3D.new();world.name="StreamingProof";root.add_child(world)
	var material:=StandardMaterial3D.new();material.albedo_color=Color(.4,.5,.25)
	Shore.build_land(world,material)
	var legacy_count:=world.get_child(0).get_child_count()
	stream=Stream.new();world.add_child(stream);stream.configure(material)
	stream.chunk_ready.connect(on_chunk)
	await frames(2)
	var initial_memory:=Performance.get_monitor(Performance.MEMORY_STATIC)
	check("resident legacy terrain remains the same100 original meshes",legacy_count==100)
	check("legacy readiness is resident while cold rural ground is not",stream.is_ground_ready(Vector3(0,7,210)) and not stream.is_ground_ready(Vector3(0,8,235)) and ray(Vector3(0,8,235)).is_empty())
	check("nonfinite and out-of-world observers cannot claim readiness",not stream.is_ground_ready(Vector3(NAN,0,0)) and not stream.is_ground_ready(Vector3(0,0,3000)))
	check("nonfinite prefetch radii and lifetimes cannot enqueue work",not stream.pin_ground(Vector3(0,7,218),NAN,2) and not stream.pin_ground(Vector3(0,7,218),8,INF) and not stream.is_area_ready(Vector3(0,7,210),NAN) and stream.diagnostics().pins==0)
	var inputs:Array=[Vector3(INF,0,0),"invalid",Vector3(0,0,210),Vector3(1,0,210)]
	for i in 12:inputs.append(Vector3(-620+i*100,0,450+i*90))
	stream.set_observers(inputs)
	check("observer union rejects invalid duplicates and has a hard eight-focus cap",stream.diagnostics().observers==8)
	actor=CharacterBody3D.new();actor.collision_layer=2;actor.collision_mask=1;actor.floor_snap_length=.4
	var collision:=CollisionShape3D.new();var capsule:=CapsuleShape3D.new()
	capsule.height=1.76;capsule.radius=.3;collision.shape=capsule;collision.position.y=.90
	actor.add_child(collision);world.add_child(actor)
	actor.position=Vector3(0,Shore.height(0,206)+.025,206)
	stream.set_observers([actor.position])
	var early:=Vector3(0,Rural.height(0,218),218)
	check("legacy-crossing footprint requires the actual streamed edge collider",not stream.is_area_ready(Vector3(0,7,215),4))
	var first_ready:=await wait_for(func():return stream.is_area_ready(early,3),12)
	check("worker prepares real nearby collision before exposing readiness",first_ready and not ray(early).is_empty(),stream.diagnostics())
	# The retained road now crosses an actually incised stream. Use the shipped
	# deck geometry while walking, then remove it before terrain-only ray checks.
	var crossings:=Node3D.new();world.add_child(crossings)
	for definition:Dictionary in Rural.BRIDGES:
		var bridge:=Bridge.new();bridge.configure(definition);crossings.add_child(bridge)
	await frames(2)
	var walked:=0.0;var unsupported:=false;var blocked:=0;var max_error:=0.0;var max_step:=0.0
	var max_error_at:Dictionary={}
	var targets:Array[Vector3]=[Vector3(0,0,216),Vector3(0,0,260),Vector3(-45.0*50.0/85.0,0,310)]
	var target_index:=0
	var pin_after:=0
	for step in 1400:
		stream.set_observers([actor.global_position])
		var offset:=targets[target_index]-actor.position;offset.y=0
		if offset.length()<.15 and target_index<targets.size()-1:
			target_index+=1;offset=targets[target_index]-actor.position;offset.y=0
		var direction:=offset.normalized()
		var next:=actor.global_position+direction*(5.6/60.0)
		var ready:bool=stream.is_area_ready(next,2.0)
		actor.velocity.x=direction.x*5.6 if ready else 0.0
		actor.velocity.z=direction.z*5.6 if ready else 0.0
		if not ready:
			blocked+=1
			if Time.get_ticks_msec()>pin_after:
				stream.pin_ground(next+Vector3(0,0,8),12,3);pin_after=Time.get_ticks_msec()+250
		actor.velocity.y-=9.8/60.0
		var before:=actor.global_position
		actor.move_and_slide()
		walked+=Vector2(before.x-actor.position.x,before.z-actor.position.z).length()
		max_step=maxf(max_step,before.distance_to(actor.position))
		var expected:=Rural.walk_height(actor.position.x,actor.position.z)
		var error:=absf(actor.position.y-expected)
		if error>max_error:
			var hit:=ray(actor.position)
			max_error=error;max_error_at={"position":actor.position,"expected":expected,"hit_y":hit.position.y if not hit.is_empty() else null,"hit_normal":hit.normal if not hit.is_empty() else null,"velocity":actor.velocity}
		if actor.position.y<expected-.2:unsupported=true
		await physics_frame
		if target_index==targets.size()-1 and offset.length()<.18:break
	check("capsule walks continuously from old shoreline into rural terrain",actor.position.z>=300 and walked>94 and max_step<.25,{"metres":walked,"final":actor.position,"max_step_m":max_step,"blocked_frames":blocked})
	check("real moving feet never fall through or jump to terrain or physical bridge",not unsupported and max_error<.20,{"max_surface_error_m":max_error,"largest_gap":max_error_at})
	check("ready signal does not precede physics-server synchronization",not premature_ready and notices>0,{"physical_ready_notifications":notices})
	crossings.queue_free();await frames(3)
	var idle:=await wait_for(quiet,35)
	await frames(3)
	record("local_walk_settled")
	check("bounded initial rings eventually finish without worker starvation",idle,stream.diagnostics())
	var backdrop:Dictionary=stream.diagnostics()
	check("one bounded coarse backdrop covers the complete district visually",backdrop.backdrop_ready and backdrop.backdrop_vertices>3000 and backdrop.backdrop_vertices<12000 and stream._backdrop.get_child_count()==1 and stream._backdrop.get_child(0) is MeshInstance3D,{"vertices":backdrop.backdrop_vertices,"triangles":backdrop.backdrop_triangles,"array_bytes":backdrop.backdrop_array_bytes})
	var far:=Vector3(-650,100,1950)
	check("whole-world backdrop never loads distant physics",not stream.is_ground_ready(far) and ray(far).is_empty())
	var coverage:=true
	for key in stream._cells:
		coverage=coverage and (stream._coverage.get_pixel(key.x,key.y).r>.5)==bool(stream._cells[key].visual.visible)
	check("768-byte coverage texture excludes loaded detail from the backdrop",coverage and backdrop.coverage_texture_bytes==768)
	var levels:Array=stream.diagnostics().lod_counts
	check("real near middle and distant meshes use all three resolution levels",levels[0]>0 and levels[1]>0 and levels[2]>0,levels)
	var body_count:int=stream.diagnostics().physics_cells
	check("only nearby terrain owns collision instead of all visible terrain",body_count>0 and body_count<int(stream.diagnostics().resident_cells))
	check("regular cells use compact native heightmap collision",int(stream.diagnostics().heightmap_cells)>0)
	var visual_collision_error:=0.0;var visual_samples:=0
	for entry in stream._cells.values():
		if not entry.physics or not entry.heightmap:continue
		var arrays:Array=entry.visual.mesh.surface_get_arrays(0)
		var verts:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
		for triangle in [3,31,71,218,512,911,1340,1761]:
			var index:int=triangle*3
			var at:Vector3=(verts[indices[index]]+verts[indices[index+1]]+verts[indices[index+2]])/3.0+entry.node.position
			var hit:=ray(at)
			visual_collision_error=maxf(visual_collision_error,absf(at.y-hit.position.y) if not hit.is_empty() else 1000.0)
			visual_samples+=1
	check("native heightmap metres and triangle support match visible terrain",visual_samples>=32 and visual_collision_error<.005,{"samples":visual_samples,"max_error_m":visual_collision_error})
	var shadows:=true;var far_without_physics:=true;var masked:=false
	for entry in stream._cells.values():
		shadows=shadows and entry.visual.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and entry.visual.material_override==material
		if int(entry.lod)==2:far_without_physics=far_without_physics and entry.body==null
		var colors:PackedColorArray=entry.visual.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		for color in colors:
			if color.r>.9:masked=true;break
	check("terrain shares one material and spends no per-chunk shadow pass",shadows)
	check("far visual LODs do not retain hidden concave physics",far_without_physics)
	check("surveyed roads provide real per-vertex shader masks",masked)
	# The live streamed edge meets the actual old mesh's collision surface.
	stream.set_observers([Vector3(0,7,218)])
	await wait_for(func():return stream.is_area_ready(Vector3(0,7,218),50),16)
	await frames(3)
	var seam_error:=0.0;var seam_hits:=true
	for x in [-48.0,-24.0,-2.4,0.0,2.4,24.0,48.0]:
		var a:=ray(Vector3(x,0,215.999));var b:=ray(Vector3(x,0,216.001))
		seam_hits=seam_hits and not a.is_empty() and not b.is_empty()
		if not a.is_empty() and not b.is_empty():seam_error=maxf(seam_error,absf(a.position.y-b.position.y))
	check("original north edge and streamed collision meet without a seam step",seam_hits and seam_error<.025,{"max_step_m":seam_error})
	var overlap:=false;var skirt_faces:=false;var measured:=0
	for key in stream._cells:
		var entry:Dictionary=stream._cells[key]
		if not entry.physics:continue
		var shape:Shape3D=entry.body.get_child(0).shape
		if shape is HeightMapShape3D:
			var rect:Rect2=stream._cell_rect(key)
			overlap=overlap or rect.intersection(Rural.LEGACY_BOUNDS).has_area()
			var volume:=rect.size.x*rect.size.y
			measured+=int(volume/2)
			continue
		var faces:PackedVector3Array=(shape as ConcavePolygonShape3D).get_faces()
		for i in range(0,faces.size(),3):
			var point:Vector3=(faces[i]+faces[i+1]+faces[i+2])/3.0+entry.node.position
			if Rural.LEGACY_BOUNDS.grow(-.001).has_point(Vector2(point.x,point.z)):overlap=true
			if point.y<Rural.height(point.x,point.z)-3.0:skirt_faces=true
		measured+=faces.size()/3
	check("streamed collision never overlaps the resident legacy rectangle",not overlap and measured>1000,{"triangles_checked":measured})
	check("crack-covering render skirts never become collision walls",not skirt_faces)
	var remote:=Vector3(-250,34,800)
	stream.set_observers([Vector3(0,7,218),remote])
	var remote_ready:=await wait_for(func():return stream.is_area_ready(remote,4),14)
	await frames(3)
	var remote_key:Vector2i=stream.cell_for(remote)
	var remote_mesh:WeakRef
	var remote_shape:WeakRef
	if stream._cells.has(remote_key):
		remote_mesh=weakref(stream._cells[remote_key].visual.mesh)
		remote_shape=weakref(stream._cells[remote_key].body.get_child(0).shape)
	check("distant observer receives real ground while local view remains loaded",remote_ready and not ray(remote).is_empty() and stream.is_ground_ready(early))
	check("remote-only terrain collision does not add a distant render pass",remote_ready and not bool(stream._cells[remote_key].visual.visible))
	stream.set_observers([Vector3(0,7,218)])
	await frames(3)
	check("unload hysteresis preserves a recently required distant collider",not ray(remote).is_empty())
	var removed:=await wait_for(func():return not stream._cells.has(remote_key),6)
	await frames(3)
	check("departed observer collision is actually removed from physics",removed and ray(remote).is_empty())
	check("unloaded mesh and terrain shape references are actually released",remote_mesh!=null and remote_mesh.get_ref()==null and remote_shape!=null and remote_shape.get_ref()==null)
	await wait_for(quiet,25)
	var approach:=Vector3(280,92,1530)
	var previously_ready:bool=stream.pin_ground(approach,8,2)
	var pin_ready:=await wait_for(func():return stream.is_area_ready(approach,3),4)
	check("short approach pin prepares collision without moving or teleporting observer",not previously_ready and pin_ready and not ray(approach).is_empty())
	var pin_expired:=await wait_for(func():return stream.diagnostics().pins==0 and not stream.is_ground_ready(approach),7)
	check("expired approach pin releases both request and actual collider",pin_expired and ray(approach).is_empty())
	record("remote_and_pin_unloaded")
	# Retarget an actual running numerical job; no worker is force-terminated.
	var discarded_before:int=stream.diagnostics().jobs_discarded
	stream.set_observers([Vector3(-570,100,1150)])
	await wait_for(func():return stream._thread!=null and stream._thread.is_alive(),3)
	stream.set_observers([Vector3(500,120,1750)])
	var changed_ready:=await wait_for(func():return stream.is_area_ready(Vector3(500,120,1750),3),12)
	check("retargeting discards obsolete worker result and prepares new focus",changed_ready and int(stream.diagnostics().jobs_discarded)>discarded_before)
	var union:Array=[]
	for at in [Vector3(-600,80,400),Vector3(-400,45,700),Vector3(-180,50,1000),Vector3(0,75,1350),Vector3(300,92,1500),Vector3(570,160,1800),Vector3(600,70,450),Vector3(300,45,800)]:union.append(at)
	stream.set_observers(union)
	var all_ready:=await wait_for(func():return union.all(func(at):return stream.is_area_ready(at,2)),25)
	check("eight separated observer centres all receive physical ground",all_ready,{"state":stream.diagnostics()})
	var max_resident:=0;var max_physics:=0;var max_bytes:=0
	for i in 4:
		var at:=Vector3(-440+i*260,80,500+(i%2)*950)
		stream.set_observers([at])
		var ready:=await wait_for(func():return stream.is_area_ready(at,3),10)
		check("repeated region transition %d loads its actual collision"%i,ready and not ray(at).is_empty())
		var state:Dictionary=stream.diagnostics()
		max_resident=maxi(max_resident,state.resident_cells);max_physics=maxi(max_physics,state.physics_cells);max_bytes=maxi(max_bytes,state.estimated_array_bytes)
	check("travel and observer union respect hard resident physics and worker limits",int(stream.diagnostics().resident_peak)<=Stream.MAX_CELLS and int(stream.diagnostics().physics_peak)<=Stream.MAX_PHYSICS_CELLS and int(stream.diagnostics().worker_peak)==1,{"peak_cells":stream.diagnostics().resident_peak,"peak_physics":stream.diagnostics().physics_peak,"estimated_array_bytes":max_bytes})
	check("numeric work stayed off main and resource finalization stayed on main",not stream.diagnostics().worker_was_main and not stream.diagnostics().finalize_was_worker)
	record("repeated_travel")
	stream.set_observers([])
	var empty:=await wait_for(func():return stream.diagnostics().resident_cells==0 and quiet(),8)
	await frames(5)
	var memory_after:=Performance.get_monitor(Performance.MEMORY_STATIC)
	check("all streamed resources unload after the final observer leaves",empty and stream.get_child_count()==0 and stream.diagnostics().loaded==stream.diagnostics().unloaded,stream.diagnostics())
	check("repeated load-unload leaves bounded actual static memory",memory_after-initial_memory<8*1024*1024,{"before_bytes":initial_memory,"after_bytes":memory_after,"delta_bytes":memory_after-initial_memory})
	stream.set_observers([Vector3(-520,110,1640)])
	var active:=await wait_for(func():return stream._thread!=null and stream._thread.is_alive(),3)
	var stopped:=Time.get_ticks_usec();stream.shutdown()
	check("explicit shutdown joins an active job and clears owned resources",active and not stream.diagnostics().worker_active and stream.get_child_count()==0,{"join_ms":(Time.get_ticks_usec()-stopped)/1000.0})
	stream.configure(material);stream.set_observers([Vector3(400,100,1200)])
	active=await wait_for(func():return stream._thread!=null and stream._thread.is_alive(),3)
	var reference:WeakRef=weakref(stream)
	stream.queue_free();await frames(3)
	check("actual SceneTree teardown safely joins a still-running worker",active and reference.get_ref()==null)
	world.queue_free();await frames(3)
	var passed:=checks.all(func(c):return c.passed)
	DirAccess.make_dir_recursive_absolute("res://build")
	var file:=FileAccess.open("res://build/world-stream.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"passed":passed,"checks":checks,"samples":samples,"engine":Engine.get_version_info().string,"renderer":"headless","physical_android_device":false,"elapsed_wall_seconds":(Time.get_ticks_msec()-began)/1000.0},"\t"));file.close()
	print("OROM_WORLD_STREAM_OK "+str(checks.size()) if passed else "OROM_WORLD_STREAM_FAILED")
	quit(0 if passed else 1)
