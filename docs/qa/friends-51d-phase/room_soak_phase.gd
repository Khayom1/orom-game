extends "res://qa/room_civic_soak_peer.gd"
## Passive lab observer only. No writes to gameplay state. Same inherited strict 790s test.
## The two observer nodes bracket script processing by priority, not the actual Jolt step
## or every SceneTree signal. Outside spans may include scheduling or normal frame waits.
class Edge extends Node:
	var watch: Callable
	var tail: bool
	func _process(_dt:float)->void:
		watch.call(3 if tail else 2)
	func _physics_process(_dt:float)->void:
		watch.call(1 if tail else 0)
var since_us:=-1
var last_edge:=-1
var next_snapshot:=0
var next_slow_log:=0
var interval_max:=PackedInt64Array([0,0,0,0,0])
var interval_count:=PackedInt64Array([0,0,0,0,0])
var slow_count:=0
var signal_labels:=["physics-script-window","idle-script-window","outside-script-windows","unpaired-physics","unpaired-idle"]
func stage_legal(at:Vector3)->bool:
	var ok:=await super.stage_legal(at)
	if not ok:return false
	for tail in [false,true]:
		var node:=Edge.new();node.name="QAFrameEnd" if tail else "QAFrameStart"
		node.tail=tail;node.watch=record_edge
		var priority:=1000000000 if tail else -1000000000
		node.process_priority=priority;node.process_physics_priority=priority;root.add_child(node)
	return true
func record_edge(edge:int)->void:
	var now:=Time.get_ticks_usec()
	if since_us>=0:
		var k:=2
		if last_edge==0:k=0 if edge==1 else 3
		elif last_edge==2:k=1 if edge==3 else 4
		var elapsed:=now-since_us
		interval_max[k]=maxi(interval_max[k],elapsed)
		interval_count[k]+=1
		if elapsed>=500000:
			slow_count+=1
			if now>=next_slow_log:
				print("PHASE_SLOW ",role," ",JSON.stringify({"ticks_us":now,"from_edge":last_edge,"to_edge":edge,"category":signal_labels[k],"elapsed_us":elapsed,"physics_frame":Engine.get_physics_frames(),"idle_frame":Engine.get_process_frames()}))
				next_slow_log=now+250000
	since_us=now;last_edge=edge
	if edge!=3 or now<next_snapshot:return
	next_snapshot=now+5000000
	var status:={"ticks_us":now,"phase":str(game.lan.phase),"edge_max_us":Array(interval_max),"edge_counts":Array(interval_count),"slow_seen_total":slow_count,
		"idle_monitor_us":roundi(Performance.get_monitor(Performance.TIME_PROCESS)*1e6),"physics_monitor_us":roundi(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1e6),
		"active_objects_3d":int(Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)),"solver_pairs_3d":int(Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS)),
		"physics_frame":Engine.get_physics_frames(),"idle_frame":Engine.get_process_frames()}
	var wire=game.lan._civic
	if wire!=null and is_instance_valid(wire.services.folk):
		var folk=wire.services.folk
		status["school_minute"]=folk.synced_minute
		if is_instance_valid(folk.room):
			status["school_batch_refreshes"]=folk.room.refreshes;status["school_seats"]=folk.room.seated_count
	if wire!=null and is_instance_valid(wire.services.light):status["light_mode"]=wire.services.light.mode
	if wire!=null and is_instance_valid(wire.services.weather):status["rain_or_drying"]=wire.services.weather.active_weather
	if wire!=null and is_instance_valid(wire.services.fleet):
		var fleet=wire.services.fleet
		status["service_guest_ghost_ids"]=fleet.ghosts.keys()
		if is_instance_valid(fleet.director):
			var active_roles:=[]
			for key in fleet.director.cars:
				if is_instance_valid(fleet.director.cars[key].body):active_roles.append(str(key))
			status["service_host_bodies"]=active_roles;status["service_deploy_count"]=fleet.director.deployment_count
	print("PHASE_SNAPSHOT ",role," ",JSON.stringify(status))
	interval_max.fill(0);interval_count.fill(0)
