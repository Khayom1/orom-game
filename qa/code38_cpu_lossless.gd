extends SceneTree
## Exact before/after state parity. Timings are CPU-only on the runner.
const Old=preload("res://qa/fixtures/a35_condition_before.gd")
const New=preload("res://game/yozgand/fleet/runtime/condition/vehicle_condition.gd")
const Area=preload("res://game/yozgand/yozgand_real.tscn")
var bad:=0
var checks:=0
func _initialize()->void:run.call_deferred()
func ck(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		bad+=1
		if bad<8:printerr("CPU_PARITY_FAIL ",label)
func frame(i:int)->Dictionary:
	var phase:=i%180
	var powered:=phase<84 and i%199!=0
	var rolling:=phase<122
	var impact:=i%601==0
	return {"frame":i,"distance_mm":450 if rolling else 0,"ignition":i%199!=0,"powered":powered,"hard_brake":rolling and not powered,"load_bp":9700 if powered else 0,"roughness_bp":8000,"coolant_deci_c":900,"overrev":false,"towed":false,"impact_id":i/601 if impact else 0,"impact_delta_v_mm_s":8000 if impact else 0,"impact_zone":"front" if impact else "none"}
func run_store(script:GDScript,free:bool,samples:Array)->int:
	var store=script.new(free)
	store.create_vehicle("a35_test","rural_hatch")
	var started:=Time.get_ticks_usec()
	for item:Dictionary in samples:store.tick_vehicle("a35_test",item)
	return Time.get_ticks_usec()-started
func oracle(route:Node3D,p:Vector2)->Vector3:
	var best:=INF;var nearest_q:=-1;var nearest_t:=0.0
	for q in route._local_segments(p):
		var a:Vector2=route._segment_origins[q];var d:Vector2=route._segment_steps[q]
		var t:=clampf((p-a).dot(d)/route._segment_length2[q],0.,1.)
		var ds:=p.distance_squared_to(a+d*t)
		if ds<best:best=ds;nearest_q=q;nearest_t=t
	if nearest_q<0:return Vector3.INF
	var q:=nearest_q
	return Vector3(lerpf(route.station[q],route.station[q+1],nearest_t),lerpf(route.frames[q].y,route.frames[q+1].y,nearest_t),sqrt(best))
func run()->void:
	var samples:Array[Dictionary]=[]
	for i in range(1,3601):samples.append(frame(i))
	for free:bool in [false,true]:
		var before=Old.new(free);var after=New.new(free)
		var a:Dictionary=before.create_vehicle("a35_test","rural_hatch")
		var b:Dictionary=after.create_vehicle("a35_test","rural_hatch")
		ck(a==b and a.ok,"create %s"%free)
		for sample:Dictionary in samples:
			a=before.tick_vehicle("a35_test",sample);b=after.tick_vehicle("a35_test",sample)
			ck(a==b,"tick %s %s"%[free,sample.frame])
			if sample.frame%31==0:ck(before.project_vehicle("a35_test")==after.project_vehicle("a35_test"),"view")
			if sample.frame%137==0:
				ck(before.tick_vehicle("a35_test",{})==after.tick_vehicle("a35_test",{}),"invalid")
			if a.get("ok",false) and b.get("ok",false):
				b.view.condition.components.body=0
				ck(before.project_vehicle("a35_test")==after.project_vehicle("a35_test"),"no result alias")
		ck(before.snapshot()==after.snapshot(),"serialized whole store")
		ck(before.checkpoint_one("a35_test")==after.checkpoint_one("a35_test"),"serialized single vehicle")
		var old_times:Array[int]=[];var new_times:Array[int]=[]
		for i in 5:
			if i%2==0:
				old_times.append(run_store(Old,free,samples));new_times.append(run_store(New,free,samples))
			else:
				new_times.append(run_store(New,free,samples));old_times.append(run_store(Old,free,samples))
		old_times.sort();new_times.sort()
		print("CPU_CONDITION free=",free," old_us=",old_times[2]," new_us=",new_times[2])
	var world:=Area.instantiate() as Node3D
	root.add_child(world)
	var route:Node3D=world.corridor
	if not is_instance_valid(route):quit(2);return
	for i in range(0,route.frames.size(),4):
		var p:Vector3=route.frames[i]
		for side:float in [-39.0001,-39.,-38.9999,0.,38.9999,39.,39.0001]:
			var center:=Vector2(p.x+side,p.z)
			var ahead:=center+Vector2(0,2.2)
			for x:Vector2 in [center,ahead,center,center]:
				ck(route.nearest(x)==oracle(route,x),"exact repeat boundary")
	for x:Vector2 in [Vector2(-15000,-18000),Vector2(18000,15000),Vector2.ZERO]:
		ck(route.nearest(x)==oracle(route,x),"far")
	world.queue_free();await process_frame;await process_frame
	print("CPU_PARITY ",checks-bad,"/",checks)
	quit(0 if bad==0 else 1)
