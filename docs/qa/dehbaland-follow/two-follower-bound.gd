extends SceneTree
const Motion=preload("res://game/people/village_route_follower.gd")
const Body=preload("res://game/people/district_actor.gd")
class Controls extends Node:
	var vehicle_mode:=false
class Visit extends Node:
	var visit_controls:Node
class Director extends Node3D:
	var session:Node
	var player:CharacterBody3D
	func _watched(at:Vector3)->bool:return get_viewport().get_camera_3d().is_position_in_frustum(at+Vector3.UP)
	func foot(p:Vector3)->Vector3:return Vector3(p.x,0,p.z)
var n:=0
var failed:=0
func check(ok:bool,msg:String)->void:
	n+=1
	if not ok:failed+=1;printerr("FOLLOW_LIMIT_FAIL ",msg)
func _initialize()->void:run.call_deferred()
func run()->void:
	var d:=Director.new();root.add_child(d)
	var p:=CharacterBody3D.new();d.add_child(p);d.player=p
	var v:=Visit.new();d.add_child(v);var controls:=Controls.new();v.add_child(controls);v.visit_controls=controls;d.session=v
	var m:=Motion.new();var xz:Vector2=Motion.ROAD[0]
	p.global_position=Vector3(xz.x+5,0,xz.y)
	var c:=Camera3D.new();d.add_child(c);c.current=true;c.global_position=p.global_position+Vector3.UP*1.5;c.look_at(Vector3(xz.x,1.1,xz.y))
	var actors:Array=[]
	for slot in 3:
		var a:=Body.new();d.add_child(a);a.global_position=Vector3(xz.x,0,xz.y+(slot-1)*.8);actors.append(a)
	await physics_frame
	controls.vehicle_mode=true
	check(not m.begin(d,actors[0],"a",0.) and m.actors.is_empty(),"no route from a vehicle")
	controls.vehicle_mode=false
	d.session=null
	check(not m.begin(d,actors[0],"a",0.) and m.actors.is_empty(),"no route without a live observer")
	d.session=v
	check(m.begin(d,actors[0],"a",0.),"first observed local identity")
	check(m.begin(d,actors[1],"b",0.),"second observed local identity")
	check(not m.begin(d,actors[2],"c",0.) and m.actors.size()==2,"third actor never allocates a long route")
	check(actors[0].road.size()<=14 and actors[1].road.size()<=14,"each checks only a short current shoulder chunk")
	m.forget("a");m.forget("b")
	c.look_at(c.global_position+Vector3.RIGHT)
	var first:CharacterBody3D=actors[0]
	check(not m.begin(d,first,"a",1.) and m.actors.is_empty(),"camera facing away cannot pre-spawn future chunk")
	d.queue_free();await process_frame;print("NATIVE_FOLLOW_BOUNDS ",n-failed,"/",n);quit(0 if failed==0 else 1)
