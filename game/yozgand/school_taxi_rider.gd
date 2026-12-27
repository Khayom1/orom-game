extends RefCounted
## One identity from its own mapped doorstep to the school stand, real seat
## and destination. Far travel is a cursor on the *same* path, not a new NPC.
const Actor=preload("res://game/people/district_actor.gd")
const Seated=preload("res://game/people/seated_near.gd")
const CabinFit=preload("traffic_cabin_fit.gd")
const Book=preload("school_taxi_register.gd")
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
var dodge:=false
func prepare(owner:Node3D,row:Dictionary,path:PackedVector3Array,index:int)->void:
	d=owner;p=row;id=row.id;slot=index;start(path)
func start(path:PackedVector3Array)->void:
	paths=path;leg=1;arrived=false;position=path[0];phase="walking";at_door=false;dodge=false;coarse_elapsed=0.
func _remove()->void:
	if is_instance_valid(body):
		body.hide();body.collision_layer=0;body.queue_free();body=null
func retire()->void:
	_remove();unseat()
func unseat()->void:
	if is_instance_valid(seat):seat.hide();seat.queue_free();seat=null
func seat_on(car:RefCounted)->void:
	if not Book.allowed_seat(p,slot):
		unseat();return
	if not is_instance_valid(car) or not is_instance_valid(car.body) or d.player.global_position.distance_squared_to(car.body.global_position)>20.*20.:
		unseat();return
	if is_instance_valid(seat):return
	var src:PackedScene=d.pool.get_scene(p.art,false);if src==null:return
	seat=Seated.new();car.body.add_child(seat);seat.setup(p,src,false)
	seat.position=Book.SEATS[slot];seat.rotation.y=PI
	# A seated passenger moves with the real chassis. One settled pose needs
	# no 60 Hz clips, IK or collision hulls in a closed car.
	seat.freeze_cabin_pose()
	CabinFit.fit_taxi_passenger(car.body,seat,slot)
func board()->void:
	_remove();phase="aboard"
func _cam_watches(q:Vector3)->bool:
	return d._watched(q)
func observer(eye:Vector3)->Vector3:
	if is_instance_valid(d) and d.has_meta(&"room_transit_owner"):
		var owner:Node=(d.get_meta(&"room_transit_owner") as WeakRef).get_ref() as Node
		if is_instance_valid(owner):return owner.interest_eye(position,eye)
	return eye
func step(dt:float,eye:Vector3)->void:
	eye=observer(eye)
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
	if not body.has_meta(&"planar_trip"):
		body.set_meta(&"street_trip",true);body.set_meta(&"planar_trip",true)
	# One checked pedestrian corridor owns this leg. Side-stepping toward an
	# untested endpoint used to send people into lanes or across a fence.
	if not arrived and body.guided_arrived:
		if leg+1>=paths.size():arrived=true
		else:
			leg+=1;body.follow_once(PackedVector3Array([paths[leg]]))
	position=body.global_position
