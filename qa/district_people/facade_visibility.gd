extends SceneTree
## Reproducible isolated Godot physics/LOS fixture at a real recorded game door.
## Checks the privacy-screen handoff under both witnessed and blocked sight.
## The stock-title scene and real movement are separately covered by facade_daily.
const Sim:=preload("res://game/people/facade_home_life.gd")
const Actor:=preload("res://game/people/district_actor.gd")
class Surface extends Node3D:
	var panj_quarter:Node
class Director extends Node3D:
	var land:=Surface.new()
	var player:=CharacterBody3D.new()
	var walkers:={}
	var rows:={}
	var duties:={}
	var sim:=Sim.new()
	var _swaps:=0
	func foot(p:Vector3,_keep_static:bool=true)->Vector3:return Vector3(p.x,0,p.z)
	func _remove(id:String)->void:
		var a:CharacterBody3D=walkers[id];a.queue_free();walkers.erase(id);sim.forget(self,id)
func _initialize()->void:run.call_deferred()
func run()->void:
	var d:=Director.new();root.add_child(d);d.add_child(d.land);d.add_child(d.player)
	var h:Dictionary=Sim.Homes.data.filter(func(v:Dictionary)->bool:return v.zone=="dehbaland")[0]
	d.sim.setup()
	var door:=d.sim._v(h.path[0]);var screen:=d.sim._v(h.screen)
	var dir:Vector3=(screen-door).normalized();var tangent:=Vector3(dir.z,0,-dir.x)
	d.player.position=door+dir*4.
	var cam:=Camera3D.new();d.add_child(cam);cam.current=true
	d.sim._update_zone(door)
	for i in 25:
		d.sim._screens(d,d.player.position);await physics_frame
	var id:String=h.resident_id;var a:=Actor.new()
	a.setup(d.sim.person(h),"facade_"+h.id,"home_return",PackedVector3Array([door]),null)
	a.position=door;d.add_child(a);a.guided_arrived=true;a.set_physics_process(false)
	d.walkers[id]=a;d.sim.live[id]={"goal":h.id,"ret":true,"day":0,"door_wait":0.,"aborted":false,"trail":PackedVector3Array([door])}
	cam.position=door+tangent*3.8+Vector3.UP*1.55;cam.look_at(door+Vector3.UP*.98)
	await physics_frame
	var watched:=d.sim._seen(d,door)
	d.sim._advance(d,id,1.5,d.player.position)
	var not_popped:=d.walkers.has(id)
	cam.position=door+dir*3.8+Vector3.UP*1.55;cam.look_at(door+Vector3.UP*.98)
	await physics_frame
	var blocked:=not d.sim._seen(d,door)
	if not_popped:d.sim._advance(d,id,.30,d.player.position)
	var entered:=not d.walkers.has(id) and d.sim.hidden_entries==1
	var proper:=watched and not_popped and blocked and entered
	print("FACADE_ALCOVE fully watched from OPEN side=",watched," retained while watched=",not_popped," direct camera facing door screened=",blocked," retired without walking into wall=",entered)
	d.queue_free();await process_frame;quit(0 if proper else 1)
