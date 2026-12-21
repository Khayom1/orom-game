extends RefCounted
## One identity from its own mapped doorstep to the school stand, real seat
## and destination. Far travel is a cursor on the *same* path, not a new NPC.
const Actor=preload("res://game/people/district_actor.gd")
const Seated=preload("res://game/people/seated_near.gd")
var id:String
var p:Dictionary
var d:Node3D
var paths:PackedVector3Array
var leg:=1
var position:=Vector3.ZERO
var arrived:=false
var body:CharacterBody3D
var seat:Node3D
var phase:="walking"
var slot:=0
var at_door:=false
var coarse_elapsed:=0.
var nav_retry:=0
var dodge:=false
func prepare(owner:Node3D,row:Dictionary,path:PackedVector3Array,index:int)->void:
	d=owner;p=row;id=row.id;slot=index;start(path)
func start(path:PackedVector3Array)->void:
	paths=path;leg=1;arrived=false;position=path[0];phase="walking";at_door=false;dodge=false;nav_retry=0;coarse_elapsed=0.
func _remove()->void:
	if is_instance_valid(body):
		body.hide();body.collision_layer=0;body.queue_free();body=null
func retire()->void:
	_remove();unseat()
func unseat()->void:
	if is_instance_valid(seat):seat.hide();seat.queue_free();seat=null
func seat_on(car:RefCounted)->void:
	if not is_instance_valid(car) or not is_instance_valid(car.body) or d.player.global_position.distance_squared_to(car.body.global_position)>20.*20.:
		unseat();return
	if is_instance_valid(seat):return
	var src:PackedScene=d.pool.get_scene(p.art,false);if src==null:return
	seat=Seated.new();car.body.add_child(seat);seat.setup(p,src,false)
	seat.position=preload("school_taxi_register.gd").SEATS[slot];seat.rotation.y=PI
	# A seated passenger moves with the real chassis. One settled pose needs
	# no 60 Hz clips, IK or collision hulls in a closed car.
	seat.set_process(false)
func board()->void:
	_remove();phase="aboard"
func _cam_watches(q:Vector3)->bool:
	return d._watched(q)
func step(dt:float,eye:Vector3)->void:
	if phase not in ["walking","at_site","queue"]:return
	if leg>=paths.size():arrived=true;leg=paths.size()-1
	var flat:=Vector2(eye.x-position.x,eye.z-position.z).length()
	if flat>57.:
		if is_instance_valid(body):position=body.global_position;_remove()
		if arrived:return
		coarse_elapsed+=dt
		if coarse_elapsed<.20:return
		var interval:=coarse_elapsed;coarse_elapsed=0.
		var budget:=interval*(1.04 if p.category=="elder" else 1.25)*(5. if flat>120. else 1.)
		while budget>0. and not arrived:
			var target:=paths[leg];var a:=Vector2(position.x,position.z);var b:=Vector2(target.x,target.z);var distance:=a.distance_to(b)
			var q:=a.move_toward(b,budget);position=Vector3(q.x,target.y,q.y)
			if distance<=budget+.0001:
				budget-=distance
				if leg+1>=paths.size():arrived=true
				else:leg+=1
			else:break
		return
	if not is_instance_valid(body):
		var feet:Vector3=d.foot(position)
		if not feet.is_finite() or not d.free_at(feet) or d.pool.get_scene(p.art,false)==null:return
		body=Actor.new();body.setup(p,"market_taxi","waiting_taxi" if arrived else "taxi_walk",PackedVector3Array([feet]),d.pool)
		body.position=d.to_local(feet+Vector3.UP*.025);d.add_child(body);body.update_art(false);body.standing=0.
		body.follow_once(PackedVector3Array([paths[leg]]))
	# A stalled guided civilian tries a short supported, capsule-clear
	# detour, never an unchecked warp through a tree, car or another person.
	if not arrived and body.blocked_ticks>nav_retry:
		nav_retry=body.blocked_ticks
		var goal:Vector3=paths[leg];var ahead:=Vector3(goal.x-position.x,0.,goal.z-position.z).normalized()
		var side:=Vector3(-ahead.z,0,ahead.x)
		for signum:float in [1.,-1.]:
			var slide:Vector3=d.foot(body.global_position+side*signum*(1.+.3*(nav_retry%3))+ahead*.55)
			if slide.is_finite() and d.free_at(slide):
				body.follow_once(PackedVector3Array([slide,goal]));break
	if not arrived and body.guided_arrived:
		if leg+1>=paths.size():arrived=true
		else:
			leg+=1;body.follow_once(PackedVector3Array([paths[leg]]))
	position=body.global_position
