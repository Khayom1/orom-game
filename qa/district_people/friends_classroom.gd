extends SceneTree
## Tests network-time injection, not a network transport test. Two independent
## component instances, physical copies of the same stock school and no Solo NPCs.
const Component:=preload("res://game/people/friends_classroom.gd")
const School:=preload("res://assets/school/school_site.gd")
class Town extends Node3D:
	var built:=true
	var art:Dictionary={}
class Land extends Node3D:
	var panj:Node3D
class Session extends CanvasLayer:
	var world:Node3D
	var visitor:CharacterBody3D
	var _app_paused:=false
	var _app_focused:=true
	func active()->bool:return true
var minute:=-1.
var failures:=0
var passed:=0
var copies:Array=[]
func _initialize()->void:run.call_deferred()
func expect(test:bool,msg:String)->void:
	if test:passed+=1
	else:failures+=1;printerr("SHARED_SEATS_FAIL ",msg)
func clock_read()->float:return minute
func run()->void:
	for i in 2:
		var s:=Session.new();root.add_child(s);s.world=Land.new();s.add_child(s.world)
		s.world.panj=Town.new();s.world.add_child(s.world.panj)
		var sc:=School.new();s.world.panj.add_child(sc);s.world.panj.art.school=sc
		s.visitor=CharacterBody3D.new();s.world.add_child(s.visitor)
		var c:=Component.new();s.world.add_child(c);c.setup(s,clock_read)
		copies.append(c)
	for m:float in [-1.,484.,506.,765.,1300.,-1.]:
		minute=m
		for c:Node3D in copies:
			c._physics_process(.4);c._physics_process(.4)
		var a:Dictionary=copies[0].occupied_seats();var b:Dictionary=copies[1].occupied_seats()
		expect(a==b,"cohorts match both clients %d"%m)
		expect(a.size()==(24 if m in [484.,765.] else 18 if m==506. else 0),"right count %d"%m)
	minute=765.;copies[1].session.visitor.position=Vector3(200,0,0)
	for c:Node3D in copies:c._physics_process(.4)
	expect(copies[0].occupied_seats().size()==24 and copies[1].occupied_seats().is_empty(),"remote viewers outside area do not instantiate")
	copies[1].session.visitor.position=Vector3.ZERO;copies[1]._physics_process(.4)
	expect(copies[0].occupied_seats()==copies[1].occupied_seats(),"late arriving client same cohort")
	var people:=root.find_children("*","CharacterBody3D",true,false)
	expect(people.size()==2,"only two observers, no competing mobile NPC physics")
	for c:Node3D in copies:c.session.queue_free()
	await process_frame
	print("SHARED_SCHOOL_NATIVE ",passed,"/",passed+failures)
	quit(1 if failures else 0)
