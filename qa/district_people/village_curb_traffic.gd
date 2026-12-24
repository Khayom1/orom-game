extends SceneTree
## Native layer-16 pedestrian crossing check, not a traffic/AI driving test.
const Verge=preload("res://game/people/village_home_verge.gd")
class Director extends Node3D:
	var land:Node3D
	func visit_floor_at(_x:float,_z:float)->float:return 0.
class Campus extends Node3D:
	var school:Node3D
var total:=0;var failures:=0
func expect(v:bool,msg:String)->void:
	total+=1
	if not v:failures+=1;printerr("CURB_FAIL ",msg)
func _initialize()->void:run.call_deferred()
func run()->void:
	var d:=Director.new();d.land=d;root.add_child(d)
	var c:=Campus.new();c.school=c;root.add_child(c)
	var model:=Verge.new()
	var a:Vector2=model.XZ[model.NEAR_CURB];var b:Vector2=model.XZ[model.FAR_CURB]
	var mid:=(a+b)*.5;var axis:=(b-a).normalized();var tangent:=Vector2(axis.y,-axis.x)
	var car:=AnimatableBody3D.new();car.collision_layer=16;car.collision_mask=0;car.sync_to_physics=false
	var hull:=BoxShape3D.new();hull.size=Vector3(1.85,1.55,4.6);var col:=CollisionShape3D.new();col.shape=hull;car.add_child(col)
	car.position=Vector3(mid.x,.82,mid.y);root.add_child(car);await physics_frame;await physics_frame
	for i in 6:expect(not model.clear_to_cross(d,c,float(i)*.30),"occupied crossing stays closed")
	# An approaching animated traffic body has no RigidBody linear_velocity;
	# its actual motion must be sampled before the crossing clears.
	for i in 5:
		var p:=mid+tangent*(50.-float(i)*4.)
		car.position=Vector3(p.x,.82,p.y);await physics_frame;await physics_frame
		expect(not model.clear_to_cross(d,c,1.8+float(i)*.30),"moving approach must hold")
	for i in 5:
		var p:=mid+tangent*(35.+float(i)*5.)
		car.position=Vector3(p.x,.82,p.y);await physics_frame;await physics_frame
		var go:=model.clear_to_cross(d,c,3.3+float(i)*.30)
		if i==0:expect(not go,"new clear gap is not instantaneous")
		if i>=3:expect(go,"receding vehicle clears after stable margin")
	car.position=Vector3(mid.x,.82,mid.y);await physics_frame;await physics_frame
	expect(not model.clear_to_cross(d,c,5.1),"new vehicle closes crossing again")
	car.queue_free();await physics_frame;await physics_frame
	expect(not model.clear_to_cross(d,c,5.4),"newly cleared crossing holds briefly")
	expect(not model.clear_to_cross(d,c,5.7),"second gap sample holds briefly")
	expect(model.clear_to_cross(d,c,6.01),"clear gap permits walking without moving any actor")
	# First sample a car 170 m out, then observe it closing at 27 m/s.
	# It reaches the crossing while a child would be walking across it.
	var fast:=AnimatableBody3D.new();fast.collision_layer=16;fast.sync_to_physics=false
	var cc:=CollisionShape3D.new();cc.shape=hull;fast.add_child(cc);root.add_child(fast)
	for j in 5:
		var pos:=mid+tangent*(170.-float(j)*8.1)
		fast.position=Vector3(pos.x,.82,pos.y);await physics_frame;await physics_frame
		expect(not model.clear_to_cross(d,c,6.4+float(j)*.30),"fast approach beyond old 115 m limit blocks entry")
	fast.free()
	print("VILLAGE_CURB_TRAFFIC ",total-failures,"/",total)
	d.queue_free();c.queue_free();await process_frame;quit(0 if failures==0 else 1)
