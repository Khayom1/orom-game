extends Node3D
## A shared FICTIONAL village catchment inside the existing small school, not
## a claim about actual enrollment. Its 21 assigned identities are never added
## to the separate 24+24 Panj cohorts. Binding fails closed if a physical chair
## or original gate/entry/aisle marker is missing.
const SchoolRoom:=preload("res://game/people/school_room.gd")
const Calendar:=preload("res://game/people/district_schedule.gd")
const TARGET:="debland_new_proposed"
const START:=Calendar.VILLAGE_LESSON_START
const END:=Calendar.VILLAGE_LESSON_END
var section:={}
var presentation:={}
var school:Node3D
var room:Node3D
var bound:=false
var positions:Array=[]
var age_counts:=[0,0]
func bind(world:Node3D,asset_pool:RefCounted)->bool:
	if bound:return true
	var sc:Node3D=world.get_node_or_null("CivicDestinations/school")
	if not sc:return false
	for k:String in ["Gate","FrontEntrance","Aisle","ClassroomA","ClassroomB","SideExit"]:
		if not sc.get_node_or_null("Anchors/"+k) is Marker3D:return false
	var chairs:Array=[]
	for letter:String in ["A","B"]:
		for i in range(1,13):
			var m:=sc.get_node_or_null("Seats/Seat%s%02d"%[letter,i]) as Marker3D
			if not m:return false
			var v:=sc.to_local(m.global_position)
			# Marker refers to the chair's authored reference; actual top
			# surface sits above it. Faces follow the measured double desks.
			chairs.append([v.x,v.y+.0234,v.z,PI if letter=="A" else 0.])
	var ordered:=[]
	for p:Dictionary in Calendar.PEOPLE.data:
		if p.school==TARGET:ordered.append(p)
	ordered.sort_custom(func(a:Dictionary,b:Dictionary)->bool:return int(a.seat)<int(b.seat))
	if ordered.size()!=21:return false
	var count:=[0,0];var people:={};var slots:={}
	for record:Dictionary in ordered:
		var k:=0 if int(record.age)<=11 else 1
		var index:int=count[k];if index>=12:return false
		var visual:=record.duplicate();visual.seat=k*12+index
		people[record.id]=visual;slots[record.id]=k;count[k]=index+1
	if int(count[0])!=11 or int(count[1])!=10:return false
	school=sc;positions=chairs;section=slots;presentation=people;age_counts=count
	room=SchoolRoom.new();room.name="SharedVillageDesks";add_child(room);room.configure(sc,asset_pool,chairs)
	bound=true;return true
func lesson(stamp:int)->bool:
	var m:=posmod(stamp,1440);return m>=START and m<END
func duty(p:Dictionary,base:Dictionary,stamp:int)->Dictionary:
	if not bound or not presentation.has(p.id):return base
	var m:=posmod(stamp,1440);var lane:int=presentation[p.id].seat
	if lesson(stamp):
		return {"site":"y_school","activity":"village_lesson" if Calendar.village_period_teaching(m) else "village_study_break","lane":lane}
	var gate_lag:=lane%6
	if (m>=START-18+gate_lag and m<START) or (m>=END and m<END+17+gate_lag):
		return {"site":"y_school","activity":"village_gate" if m<START else "village_dismissal","lane":lane}
	if m>=END+17+gate_lag and m<1040:
		return {"site":"","activity":"after_school","lane":lane}
	return base
func show_at(stamp:int,eye:Vector3,active:Dictionary,closeup:bool=true)->void:
	if not bound:return
	var center:=school.to_global(Vector3(-20.64,.095,-1.15))
	if not lesson(stamp) or eye.distance_squared_to(center)>46.*46.:
		if room.seated_count>0:room.release()
		return
	if closeup:room.set_observer(eye)
	room.draw_class(presentation.values(),active,stamp)
func clear()->void:
	if is_instance_valid(room):room.release()
func occupied_seats()->Dictionary:return room.seated.duplicate() if is_instance_valid(room) else {}
func teacher_lane(rank:int)->int:
	return posmod(floori(float(rank)/2.),2)
func teacher_path(d:Node3D,rank:int,study_break:=false)->PackedVector3Array:
	var group:=teacher_lane(rank)
	var z:float=-7.18 if group==0 else 4.06
	var center:float=-20.50 if group==0 else -20.10
	var path:=PackedVector3Array()
	# Students remain at their desks during this short study break. Keep the
	# teacher at the already supported classroom front instead of routing a
	# direct line through the exterior wall toward the school gate.
	var offsets:=PackedFloat64Array([0.] if study_break else [-.20,.16,0.])
	for offset:float in offsets:
		var f:Vector3=d.foot(school.to_global(Vector3(center+offset,0,z)))
		if f.is_finite():path.append(f)
	return path
func teacher_look(rank:int)->Vector3:
	var gate:String="ClassroomA" if teacher_lane(rank)==0 else "ClassroomB"
	return school.get_node("Anchors/"+gate).global_position+Vector3.UP*.86
