extends SceneTree
## Tests network-time injection, not a network transport test. Two independent
## component instances, physical copies of the same stock school and no Solo NPCs.
const Calendar:=preload("res://game/people/district_schedule.gd")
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
	var stress:=OS.get_environment("PEOPLE_CLASS_STALL")=="1"
	var track:Dictionary={}
	var missed:=0
	# Prime all archetype x study-pose combinations while actual periods run.
	for m:float in [719.,724.,751.,760.,764.,777.,785.]:
		minute=m
		for i in 4:
			for c:Node3D in copies:c._physics_process(.4)
			await process_frame
	for c:Node3D in copies:
		for k:String in c.room.batches:
			var mm:MultiMesh=c.room.batches[k].multimesh
			var mats:=[]
			for j in mm.mesh.get_surface_count():
				var mat:Material=mm.mesh.surface_get_material(j)
				if mat:mats.append(mat.get_rid().get_id())
			track["%s/%s"%[c.get_instance_id(),k]]=[mm.get_instance_id(),mm.mesh.get_instance_id(),mats]
	var before:int=Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	var tabs:=0
	for cycle in 8:
		for t:int in [718,723,728,730,733,734,740,745,750,752,757]:
			minute=float(t+cycle*1440)
			if stress and cycle==0 and t in [718,723,728,733]:OS.delay_msec(1350)
			for c:Node3D in copies:c._physics_process(.4)
			await process_frame
			var now:int=copies[0].occupied_seats().size()
			var want:=24 if (t<730 or t>=750) and Calendar.school_open(int(minute)) else 0
			expect(copies[0].occupied_seats()==copies[1].occupied_seats() and now==want,"cohorts after "+str(minute)+": "+str(now))
			for c:Node3D in copies:
				var total:=0
				for k:String in c.room.batches:
					var mm:MultiMesh=c.room.batches[k].multimesh
					total+=mm.visible_instance_count
					var mats:=[]
					for j in mm.mesh.get_surface_count():
						var mat:Material=mm.mesh.surface_get_material(j)
						if mat:mats.append(mat.get_rid().get_id())
					var key:="%s/%s"%[c.get_instance_id(),k]
					var value:=[mm.get_instance_id(),mm.mesh.get_instance_id(),mats]
					if not track.has(key):track[key]=value
					elif track[key]!=value:missed+=1
				expect(total+c.room.near_seats.size()==want and c.room.near_seats.size()<=2,"one representation per student: batches plus at most two near rigs")
			tabs+=1
	expect(missed==0,"identical actual mesh/material instance IDs through every empty/populate")
	expect(int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))<=before+2,"no progressive node growth across eight shifts")
	for c:Node3D in copies:c.session.queue_free()
	await process_frame;await process_frame;await process_frame
	print("CLASS_TURNOVER ",passed,"/",passed+failures," observations=",tabs," retained=",track.size()," replaced=",missed," 4x1350ms_stalls=",stress);quit(1 if failures else 0)
