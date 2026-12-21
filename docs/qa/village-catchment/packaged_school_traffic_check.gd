extends SceneTree
## Compound integration fixture using unchanged packaged pedestrian gap logic and
## regional civilian car controller. Synthetic straight level strip; no claim
## about authentic street alignments, visibility, or phone performance here.
const Verge=preload("res://game/people/village_home_verge.gd")
const Day=preload("res://game/yozgand/regional_traffic_day.gd")
const Car=preload("res://game/yozgand/regional_traffic_car.gd")
class Host extends Node3D:
	var land:Node3D
	var school:Node3D
	var world:Node3D
	func road_space()->PhysicsDirectSpaceState3D:return get_world_3d().direct_space_state
	func visit_floor_at(_x:float,_z:float)->float:return 0.
	func draw_road_skin(_p:Vector3)->bool:return false
class Lane extends RefCounted:
	var center:Vector3
	var tangent:Vector3
	var limit_m:=160.
	func cap(_m:float)->float:return 9.
	func pose(m:float)->Transform3D:
		return Transform3D(Basis.looking_at(tangent,Vector3.UP),center+tangent*(clampf(m,0.,limit_m)-80.))
var passes:=0;var fails:=0
func chk(ok:bool,msg:String)->void:
	if ok:passes+=1
	else:fails+=1;printerr("CROSSING_REAL_FAIL ",msg)
func _initialize()->void:run.call_deferred()
func run()->void:
	var d:=Host.new();d.land=d;d.school=d;d.world=d;root.add_child(d)
	var floorbody:=StaticBody3D.new();floorbody.collision_layer=1;var slab:=BoxShape3D.new()
	slab.size=Vector3(400.,.3,400.);var floorcol:=CollisionShape3D.new();floorcol.shape=slab
	floorcol.position=Vector3(0,-.15,0);floorbody.add_child(floorcol);d.add_child(floorbody)
	var v:=Verge.new();var a:Vector2=v.XZ[v.NEAR_CURB];var b:Vector2=v.XZ[v.FAR_CURB]
	var mid:=(a+b)*.5;var axis:=(b-a).normalized();var track:=Lane.new()
	track.center=Vector3(mid.x,0,mid.y);track.tangent=Vector3(axis.y,0,-axis.x)
	await physics_frame;await physics_frame
	for n in 2:
		var car:=Car.new();var template:Dictionary=Day.PRESETS[n]
		if not car.mount(d,{"id":98+n,"direction":n,"depart":0,"station":30.},track,template):
			chk(false,"could not mount actual baked regional car");break
		chk(car.body.collision_layer==16 and car.body.has_meta("route_trip_id"),"authored commuter hull")
		var near:=0;var midroad:=0;var released:=0;var unsafe:=0;var t:=0.
		while t<40. and car.s<138.:
			await physics_frame;car.tick(1./60.);t+=1./60.
			var allowed:=v.clear_to_cross(d,d,t)
			if car.s>=40. and car.s<77.:near+=1;unsafe+=int(allowed)
			elif absf(car.s-80.)<=5.:midroad+=1;unsafe+=int(allowed)
			elif car.s>102. and allowed:released+=1
		chk(near>120 and midroad>35 and car.casts>30 and car.s>133.,"car actually drives through junction under native collision")
		chk(unsafe==0,"never authorise entry into occupied or approaching lane")
		chk(released>45,"normal game car leaves and stable gap reopens")
		print("PACKAGED_PEDESTRIAN_CAR ",template.model," distance=",car.s-30.," approach=",near," crossing=",midroad," release=",released," unsafe=",unsafe," casts=",car.casts)
		car.release();await physics_frame;await physics_frame;track.tangent*= -1.;v.clear()
	d.queue_free();await process_frame;print("PACKAGED_SCHOOL_CAR ",passes,"/",passes+fails);quit(0 if fails==0 else 1)
