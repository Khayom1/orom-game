extends "res://qa/room_civic_peer.gd"
## Two local stock clients in independently streamed districts; QA stages the
## guest on an existing road shoulder. Neither endpoint sets the actual traffic
## schedule / traffic transform, replaces a car, nor advances the common clock.
const Times:=preload("res://game/yozgand/regional_traffic_day.gd")
func qa_local_port()->int:return 28480 # Private QA only; stock shipping slots and ports are untouched.
func load_mark(key:String)->Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(directory.path_join(key)))
func compare()->void:
	var w=game.lan._civic
	if not check(await wait_for(func()->bool:return w.minutes()>=0. and (w.features()&64)!=0 and is_instance_valid(w.road_wire.room) and w.road_wire.room.route.ready,40.),"compatible real room built the surveyed traffic routes"):return
	var t:Node=w.road_wire.room;var home:Vector3=actor.global_position
	if role=="guest":
		var picked:Dictionary={};var target:=Vector3.INF;var furthest:=0.
		for row:Dictionary in Times.candidates(w.minutes(),t.route):
			if row.complete:continue
			var tr:RefCounted=t.route.outbound if row.direction==0 else t.route.inbound
			var at:float=row.station+320.
			if at<400. or at>tr.limit_m-500.:continue
			var p:Vector3=tr.pose(at)*Vector3(3.1,.05,0.)
			if maxf(absf(p.x),absf(p.z))<1100. or p.distance_to(map.panj.global_position)<380.:continue
			var d:=p.distance_to(home)
			if d>furthest:furthest=d;picked=row;target=p
		if not check(not picked.is_empty(),"found a live commuter timetable beyond local host streaming"):return
		# Resident on a roadside before the approaching car is visible.
		var stood:=await stage_legal(target)
		if not check(stood,"guest stands on original terrain, not a synthetic floor"):return
		print("ROAD_INTEREST trip=",picked.id," at_initial_station=",picked.station," direction=",picked.direction," feet=",actor.global_position," clock=",w.minutes())
		mark("guest-commuter",{"id":picked.id,"feet":[actor.global_position.x,actor.global_position.y,actor.global_position.z]})
	else:
		if not check(await wait_for(func()->bool:return seen("guest-commuter"),45.),"fresh remote roadside interest supplied by actual playing guest"):return
	var q:Dictionary=load_mark("guest-commuter");var id:=int(q.id);var there:=p3(q.feet)
	if role=="host":
		if not check(await wait_trip(w,t,id,there,65.),"host drives the selected distant trip, publishing only route samples"):return
		var car:RefCounted=t.live[id];var start:float=car.s;var focus:Vector3=map.corridor.last_focus
		if not check(await wait_for(func()->bool:return is_instance_valid(t) and t.live.has(id) and t.live[id].s-start>6.,18.),"distant commuter moves over the source road under native host physics"):return
		check(car.skin_root==null and t.support.pages.size()>0 and t.support.pages.size()<=8,"host skips distant render and caps invisible support pages")
		check(actor.global_position.distance_to(home)<.40 and there.distance_to(home)>1200. and map.corridor.last_focus.distance_to(focus)<1.,"remote traffic leaves owner's position and stream untouched")
		check(s.fleet.cars.size()==4 and t.peak_bodies<=4,"rendered commuters add no player car slot")
		mark("host-motion",true)
		if not check(await wait_for(func()->bool:return seen("guest-motion"),25.),"second endpoint independently observed same trip"):return
		print("ROOM_COMMUTER ",role," id=",id," published=",w.road_wire.sent," metres=",snappedf(car.s-start,.01)," guest_distance_m=",snappedf(there.distance_to(home),.1)," pages=",t.support.pages.size())
	else:
		if not check(await wait_trip(w,t,id,there,72.),"visitor received and drew the same civilian trip"):return
		var ghost:Node3D=t.ghosts[id].node;var start:=ghost.global_position
		if not check(await wait_for(func()->bool:return is_instance_valid(ghost) and ghost.global_position.distance_to(start)>6.,18.),"guest sees movement rather than a static parked replica"):return
		check(t.live.is_empty() and t.support==null and not ghost is CollisionObject3D and ghost.find_children("*","CollisionObject3D",true,false).is_empty(),"visitor is render-only, not another driving authority")
		check(s.fleet.cars.size()==4 and t.ghosts.size()<=2 and t.peak_guest_rigs<=1,"four player cars and at most two interest-limited commuters")
		mark("guest-motion",true)
		if not check(await wait_for(func()->bool:return seen("host-motion"),25.),"physical authority observed advancing the same trip"):return
		print("ROOM_COMMUTER ",role," id=",id," received=",w.road_wire.received," metres=",snappedf(ghost.global_position.distance_to(start),.01))
	mark(role+"-commuter-finish",true)
	await wait_for(func()->bool:return seen(("guest" if role=="host" else "host")+"-commuter-finish"),10.)

func wait_trip(w:RefCounted,t:Node,id:int,there:Vector3,until:float)->bool:
	var end:=Time.get_ticks_msec()+roundi(until*1000.);var log_due:=0
	while Time.get_ticks_msec()<end:
		if not is_instance_valid(t):return false
		if (role=="host" and t.live.has(id) and w.road_wire.sent>2) or (role=="guest" and t.ghosts.has(id) and w.road_wire.received>2):return true
		if Time.get_ticks_msec()>=log_due:
			log_due=Time.get_ticks_msec()+3500
			var distance:=-1.;var need:=Vector3.ZERO;var raw:=-1.
			for row:Dictionary in Times.candidates(w.minutes(),t.route):
				if row.id==id:
					var track:RefCounted=t.route.outbound if row.direction==0 else t.route.inbound
					need=track.point(row.station);distance=need.distance_to(there);raw=row.station;break
			var observers:Array=t._observers;var observer_error:=-1.
			for point:Vector3 in observers:observer_error=point.distance_to(there) if observer_error<0. else minf(observer_error,point.distance_to(there))
			print("ROAD_WAIT ",role," trip=",id," station=",snappedf(raw,.1)," distance=",snappedf(distance,.1)," clock=",snappedf(w.minutes(),.1)," observer_error=",snappedf(observer_error,.1)," live=",t.live.keys()," visible=",t.ghosts.keys()," pages=",(t.support.pages.size() if is_instance_valid(t.support) else 0)," sent=",w.road_wire.sent," recv=",w.road_wire.received)
		await sleep_real(.12)
	return false
