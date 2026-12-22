extends SceneTree
## External CPU/staging observation only. Fixed-fps headless is NOT hardware FPS.
var g:Node3D
var s:CanvasLayer
var director
var market
var probes:Array[Dictionary]=[]
var failures:=0
func _initialize()->void:run.call_deferred()
func okay(b:bool,label_:String)->void:
	if not b:failures+=1;printerr("SWEEP_FAIL ",label_)
func steps(n:int)->void:
	for _i in n:await physics_frame
func place(v:Vector3)->void:
	var p:=Vector3(v.x,s.world.visit_floor_at(v.x,v.z)+.16,v.z)
	s.visitor.reset_motion();s.visitor.global_position=p;s.visitor.last_safe_position=p;s.world.set_visit_focus(p)
func run()->void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await process_frame;await process_frame
	g=current_scene
	var solo:=g.find_child("SoloButton",true,false) as Button
	if not solo:printerr("SWEEP_FAIL no Solo control");quit(2);return
	solo.pressed.emit()
	for i in 1600:
		await physics_frame;s=g.session
		if is_instance_valid(s) and not g._loading and s.active() and s.fleet.parking_ready:break
	if not is_instance_valid(s) or g._loading:printerr("SWEEP_FAIL no Solo world");quit(2);return
	okay(s.fleet.cars.size()==4 and s.fleet.failures.is_empty(),"all original playable fleet")
	market=s.world.get_node_or_null("DistrictMarketLife")
	director=market.get_node_or_null("DistrictResidents") if market else null
	if not director:printerr("SWEEP_FAIL needs integrated canonical resident work");quit(2);return
	market.clock.elapsed=483.-476.
	place(s.world.panj.approach_origin)
	for i in 550:
		await physics_frame
		if is_instance_valid(director.classroom):break
	if not is_instance_valid(director.classroom):printerr("SWEEP_FAIL no school");quit(2);return
	place(director.classroom.school.to_global(Vector3(0,0,2.5)))
	await observe("panj-school",210)
	okay(int(probes.back().pupils)>=24,"24 actual morning pupils")
	market.clock.elapsed=546.-476.
	var bazaar=s.world.panj.art["bazaar"] as Node3D
	place(bazaar.to_global(Vector3(-4.2,0.,-.76)))
	await observe("panj-market",180)
	okay(probes.back().staff>=2 and probes.back().taxi,"actual market staff and civilian taxi")
	market.clock.elapsed=574.-476.
	place(director.landmarks.y_clinic[0]+Vector3.BACK*1.4)
	await observe("yozgand-clinic",150)
	okay(probes.back().walkers>0,"real canonical walkers")
	okay(s.viewport.scaling_3d_scale==1.0 and s.viewport.size==root.size,"no resolution substitution")
	print("POPULATED_CPU_SWEEP ",JSON.stringify({"hostname_renderer":"headless CPU only","physics_ticks_per_sec":Engine.physics_ticks_per_second,"counts":probes,"target_fps_verified":false,"errors":failures}))
	current_scene.queue_free();await process_frame;await process_frame;quit(1 if failures else 0)
func observe(label_:String,warm:int)->void:
	await steps(warm)
	var dt:=PackedInt64Array();var before:=Time.get_ticks_usec()
	for i in 240:
		await physics_frame
		var now:=Time.get_ticks_usec();dt.push_back(now-before);before=now
	dt.sort()
	var taxi=s.world.get_node_or_null("PanjMarketTaxi")
	var schools=director.classroom
	probes.append({"place":label_,"warm_ticks":warm,"timed_intervals":dt.size(),"pupils":schools.seated_count if is_instance_valid(schools) else 0,"class_batches":schools.batches.size() if is_instance_valid(schools) else 0,"walkers":director.walkers.size(),"staff":market.workers.size(),"taxi":is_instance_valid(taxi) and is_instance_valid(taxi.body),"fleet":s.fleet.cars.size(),"nodes":int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),"p50_cpu_loop_us":dt[119],"p95_cpu_loop_us":dt[227],"p99_cpu_loop_us":dt[237],"max_cpu_loop_us":dt[239]})
	print("POPULATED_PROBE ",JSON.stringify(probes.back()))
