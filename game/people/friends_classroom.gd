extends Node3D
## Friends-only passive scenery for *identical* synchronized schedules.
## The caller checks protocol compatibility and supplies host authoritative time.
## No independent local clocks, NPC physics, authority polling or network frames.
const Schedule:=preload("res://game/people/district_schedule.gd")
const Classroom:=preload("res://game/people/school_room.gd")
const Pool:=preload("res://game/people/people_art.gd")
var session:CanvasLayer
var clock:Callable
var cache:=Pool.new()
var room:Node3D
var village:Node3D
var staff:Node3D
var countdown:=0.
var synced_minute:=-1
var cohort:Array=[]
func setup(s:CanvasLayer,clock_source:Callable)->void:
	assert(s!=null and clock_source.is_valid());session=s;clock=clock_source
	village=preload("res://game/people/village_classroom.gd").new();village.name="SharedVillageClassrooms";add_child(village)
	if s.world.has_method("visit_floor_at") and s.world.has_method("valid_visit_position"):
		staff=preload("res://game/people/shared_shift_staff.gd").new();staff.name="ScheduledWorkplaces";add_child(staff);staff.setup(s,village)
func _physics_process(dt:float)->void:
	if not is_instance_valid(session) or not clock.is_valid():return
	if not session.active() or session._app_paused or not session._app_focused:return
	countdown-=dt;if countdown>0.:return
	countdown=.28
	var time:=float(clock.call())
	if time<0. or not is_finite(time):
		synced_minute=-1;cohort.clear()
		if is_instance_valid(staff):staff.reset()
		if is_instance_valid(room):room.release()
		if is_instance_valid(village):village.clear()
		return
	var transit:Node=session.world.get_node_or_null("RoomBookedTransit")
	var leased:Dictionary=transit.leases if is_instance_valid(transit) and "leases" in transit else {}
	if village.bound or village.bind(session.world,cache):
		village.show_at(floori(time),session.visitor.global_position,leased)
	if is_instance_valid(staff):staff.present(time,session.visitor.global_position,room,leased)
	var panj:Node3D=session.world.get("panj")
	if not is_instance_valid(panj) or not panj.built or not panj.art.has("school"):
		if is_instance_valid(room):room.release()
		return
	var site:Node3D=panj.art.school
	if session.visitor.global_position.distance_squared_to(site.global_position)>42.*42.:
		if is_instance_valid(room):room.release()
		return
	if not is_instance_valid(room):
		room=Classroom.new();room.name="SharedPanjSeats";add_child(room);room.configure(site,cache)
	var m:=floori(time)
	if synced_minute!=m:
		cohort.clear();synced_minute=m
		for p:Dictionary in Schedule.PEOPLE.data:
			if p.school==Schedule.PANJ_SCHOOL and Schedule.at(p,m).activity in ["class","class_break"]:cohort.append(p)
	# Only the local picture changes with viewing distance. Both peers keep
	# the same seats and timetable even when just one is beside a pupil.
	room.set_observer(session.visitor.global_position)
	room.draw_class(cohort,leased,m)
func occupied_seats()->Dictionary:
	return room.seated.duplicate() if is_instance_valid(room) else {}

func occupied_village_seats()->Dictionary:
	return village.occupied_seats() if is_instance_valid(village) else {}
