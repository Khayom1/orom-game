extends SceneTree
## LR-003: real imported soles, production movement/collision and pooled surface geometry.
const Scene=preload("res://game/main.tscn")
const Shore=preload("res://game/shore.gd")
var game:Node3D
var checks:Array[Dictionary]=[]
var planted:Array[Dictionary]=[]
var observed:Dictionary={}
var mode:="walk"

func _initialize()->void:run.call_deferred()
func check(name:String,ok:bool,detail:Variant="")->void:
	checks.append({"test":name,"passed":ok,"detail":detail});print(("PASS " if ok else "FAIL ")+name+" "+str(detail))
func key(code:Key,down:bool)->void:
	var e:=InputEventKey.new();e.physical_keycode=code;e.pressed=down
	Input.parse_input_event(e);Input.flush_buffered_events()
func frames(count:int)->void:
	for i in count:
		await physics_frame
		for record:Dictionary in game.beach.records:
			if record.is_empty() or observed.has(record.sequence):continue
			observed[record.sequence]=true
			if record.source=="evaluated_player_sole":
				var row:=record.duplicate(true);row.mode=mode;planted.append(row)
func place(at:Vector3)->void:
	game.player.global_position=at;game.player.reset_motion();game.player.distance_since_step=0
	game.player.yaw=-PI/2
	await frames(18)
func run()->void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/footprints"))
	game=Scene.instantiate();game.inspection=true;root.add_child(game)
	game.frame_sampling_active=false;game.set_process(false);Engine.max_fps=0
	await place(Vector3(-6,Shore.height(-6,4.8)+.02,4.8))
	check("Support observer runs after the evaluated Player skeleton",game.beach.process_physics_priority>game.player.process_physics_priority)
	var start:Vector3=game.player.position
	key(KEY_W,true);await frames(180)
	var walking:=planted.filter(func(row):return row.mode=="walk")
	check("Actual keyboard walking produces supported left and right prints",walking.size()>=4 and walking.any(func(row):return row.side<0) and walking.any(func(row):return row.side>0),{"count":walking.size(),"distance_m":game.player.position.distance_to(start)})
	mode="run";key(KEY_SHIFT,true);await frames(72)
	var running:=planted.filter(func(row):return row.mode=="run")
	check("Actual keyboard running also stamps supported soles between audio events",running.size()>=3 and running.any(func(row):return row.side<0) and running.any(func(row):return row.side>0),{"count":running.size(),"speed_mps":game.player.locomotion_speed})
	key(KEY_W,false);key(KEY_SHIFT,false)
	for i in 60:
		await frames(1)
		if game.player.locomotion_speed<.01:break
	check("Released input physically comes to rest before the idle check",game.player.locomotion_speed<.01)
	var max_clearance:=0.0;var max_center_error:=0.0;var max_gap:=0.0;var min_normal:=1.0
	var triangle_gap:=0.0;var minimum_triangle_gap:=INF
	var mesh_indices:PackedInt32Array=game.beach.prints.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	for row in planted:
		max_clearance=maxf(max_clearance,absf(row.sole_clearance))
		var p:Vector3=row.transform.origin
		max_center_error=maxf(max_center_error,Vector2(p.x-row.sole.x,p.z-row.sole.z).length())
		min_normal=minf(min_normal,row.transform.basis.y.dot(row.normal))
		for vertex:Vector3 in row.vertices:
			var hit:Dictionary=game.beach._support(vertex)
			if hit.is_empty():max_gap=INF
			else:max_gap=maxf(max_gap,absf(vertex.y-(hit.position as Vector3).y))
		for i in range(0,mesh_indices.size(),3):
			var p0:Vector3=row.vertices[mesh_indices[i]];var p1:Vector3=row.vertices[mesh_indices[i+1]];var p2:Vector3=row.vertices[mesh_indices[i+2]]
			var middle:Vector3=(p0+p1+p2)/3.0
			var contact:Dictionary=game.beach._support(middle)
			if contact.is_empty():triangle_gap=INF
			else:
				var gap:float=middle.y-contact.position.y
				triangle_gap=maxf(triangle_gap,gap);minimum_triangle_gap=minf(minimum_triangle_gap,gap)
	check("Printed soles were actually within3.6cm support contact",not planted.is_empty() and max_clearance<=.036,{"maximum_m":max_clearance})
	check("Print centre comes from that sole, not body alternation",max_center_error<.003,{"maximum_horizontal_m":max_center_error})
	check("Tread orientation follows the physical support normal",min_normal>.999,{"minimum_dot":min_normal})
	check("Every sampled tread vertex follows the actual collision surface within2mm",max_gap<.002,{"maximum_vertical_m":max_gap})
	check("Triangle interiors neither float above nor cut through terrain creases",triangle_gap<.004 and minimum_triangle_gap>-.0005,{"maximum_gap_m":triangle_gap,"minimum_gap_m":minimum_triangle_gap})
	var before:=planted.size();await frames(80)
	check("Stationary player does not repeatedly darken one footprint",planted.size()==before)
	mode="air";game.player.global_position+=Vector3.UP*1.8;game.player.velocity=Vector3.ZERO;key(KEY_W,true)
	var first:=planted.size();var airborne:=0
	for i in 18:
		await frames(1)
		if not game.player.is_on_floor():airborne+=1
	key(KEY_W,false)
	check("Airborne moving soles cannot stamp the ground below",airborne>=12 and planted.size()==first,{"airborne_frames":airborne,"new_prints":planted.size()-first})
	await frames(55)
	var beach:Node3D=game.beach
	var dry:=Vector3(0,Shore.height(0,4),4)
	check("Ground-based guest marks still use actual sand support",beach.stamp(dry,0,1))
	var dry_record:Dictionary=beach.records[(beach.cursor+59)%60]
	var wet_z:=Shore.waterline(0)+.65
	var wet:=Vector3(0,Shore.height(0,wet_z),wet_z)
	check("Exposed wet shoreline accepts a genuine supported impression",beach.stamp(wet,0,-1))
	var wet_record:Dictionary=beach.records[(beach.cursor+59)%60]
	check("Wet sand washes out sooner than dry sand",wet_record.lifetime<dry_record.lifetime and wet_record.lifetime>=2.8,{"dry_seconds":dry_record.lifetime,"wet_seconds":wet_record.lifetime})
	var saved:int=beach.total_stamps
	check("Gravel, grass and submerged sand reject footprints",not beach.stamp(Vector3(0,Shore.height(0,12.5),12.5),0,1) and not beach.stamp(Vector3(3,Shore.height(3,86),86),0,1) and not beach.stamp(Vector3(0,Shore.height(0,0),0),0,1) and beach.total_stamps==saved)
	var wood:=StaticBody3D.new();wood.position=dry+Vector3.UP*.16
	var shape:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(.9,.32,.9);shape.shape=box;wood.add_child(shape);game.add_child(wood)
	await frames(3);saved=beach.total_stamps
	check("Actual raised prop over sand cannot receive or expose a footprint underneath",not beach.stamp(dry+Vector3.UP*.32,0,1) and beach.total_stamps==saved)
	wood.queue_free();await frames(3)
	saved=beach.total_stamps
	check("Nonfinite footprint requests are rejected atomically",not beach.stamp(Vector3(NAN,0,0),0,1) and not beach.stamp(dry,NAN,1) and not beach.stamp(dry,0,0) and beach.total_stamps==saved)
	var base_cursor:int=beach.cursor;var accepted:=0
	for i in 67:accepted+=int(beach.stamp(dry,float(i)*.03,1 if i%2==0 else -1))
	check("Long play reuses exactly60 instances and fixed texture storage",accepted==67 and beach.cursor==(base_cursor+67)%60 and beach.prints.instance_count==60 and beach.records.size()==60 and beach.surface_vertices.get_data().size()==10800,{"accepted":accepted,"texture_bytes":beach.surface_vertices.get_data().size(),"vertices_per_tread":beach.prints.mesh.surface_get_array_len(0)})
	var elapsed:float=beach.elapsed;beach.advance(2,1)
	check("Rain accelerates washout using active elapsed time",is_equal_approx(beach.elapsed-elapsed,7.4))
	elapsed=beach.elapsed;beach.advance(0,0);beach.advance(-5,0)
	check("Pause and negative intervals cannot advance or rejuvenate tracks",is_equal_approx(beach.elapsed,elapsed))
	var ok:=checks.all(func(row):return row.passed)
	FileAccess.open("res://build/footprints/native.json",FileAccess.WRITE).store_string(JSON.stringify({"passed":ok,"checks":checks,"player_contacts":planted,"engine":Engine.get_version_info().string,"scope":"Production Player, imported foot-bone poses and actual terrain/prop collision; keyboard walk/run. Initial phase placements and raised test prop disclosed. Native headless evidence, not Android rendering/performance."},"\t"))
	game.queue_free();for i in 16:await process_frame
	print("OROM_FOOTPRINTS_"+("OK" if ok else "FAILED")+" "+str(checks.size()));quit(0 if ok else 1)
