extends SceneTree
## Actual imported CC0 Porsche GLB LOD, native LR127 drive bridge, physical support.
## Does not build APK, claim phone FPS, or emulate a real passenger session.
const Porsche=preload("res://game/yozgand/porsche_911_gt3_rs.gd")
const Chassis=preload("res://game/yozgand/fleet/runtime/chassis/chassis_catalog.gd")
const Vehicle=preload("res://game/yozgand/fleet/runtime/stage/stage_vehicle.gd")
const Visual=preload("res://game/yozgand/fleet/runtime/stage/stage_visual.gd")
const Store=preload("res://game/yozgand/fleet/runtime/condition/vehicle_condition.gd")
const Registry=preload("res://game/yozgand/district_seat_registry.gd")
const SeatConstraint=preload("res://game/yozgand/chassis_seat_constraint.gd")
var checks:=0
var fails:=0
var fail_labels:Array[String]=[]
func _initialize()->void:run.call_deferred()
func ck(ok:bool,what:String)->bool:
	checks+=1
	if ok:print("PORSCHE_PASS ",what)
	else:fails+=1;fail_labels.append(what);printerr("PORSCHE_FAIL ",what)
	return ok
func ticks(n:int)->void:
	for i in n:await physics_frame
func mesh_count(nodes:Array)->Vector2i:
	var tris:=0;var draws:=0
	for n:Node3D in nodes:
		var meshes:Array=n.find_children("*","MeshInstance3D",true,false)
		if n is MeshInstance3D:meshes.push_front(n)
		for m:MeshInstance3D in meshes:
			if m.mesh==null:continue
			for i in m.mesh.get_surface_count():
				var a:Array=m.mesh.surface_get_arrays(i)
				var ix:Variant=a[Mesh.ARRAY_INDEX]
				tris+=int(ix.size()/3) if ix!=null else int(a[Mesh.ARRAY_VERTEX].size()/3)
				draws+=1
	return Vector2i(tris,draws)
func check_pivots(c:RigidBody3D)->void:
	for i in 4:
		var roll:Node3D=c._art.rolls[i];var hub:Node3D=c._art.hubs[i]
		ck(roll.get_child_count()==1 and str(roll.get_child(0).name)==Porsche.WHEEL_NAMES[i] and (roll.get_child(0) as Node3D).position.length()<.00001,"true centered tyre/rim pivot "+Porsche.WHEEL_NAMES[i])
		var cal:Node3D=hub.get_node_or_null(Porsche.CALIPER_NAMES[i])
		ck(is_instance_valid(cal) and cal.get_parent()==hub and cal.position.length()<.00001,"caliper fixed to steer/suspension hub, not roll "+Porsche.CALIPER_NAMES[i])
func run()->void:
	var art:=Visual.new();var store:=Store.new(true);var c:=Vehicle.new()
	if not ck(c.init_stage(Porsche.ROW,art,store),"native actual imported Porsche, condition, chassis and powertrain all attachable"):
		c.free();quit(2);return
	var spec:Dictionary=c.get_vehicle_spec();var drive:Dictionary=c._drivetrain
	ck(spec.mass==1450. and spec.wb==2.457 and spec.track==Vector2(1.630,1.582) and drive.gear_ratios==[3.75,2.38,1.72,1.34,1.11,.96,.84] and drive.final_drive==4.27 and drive.power_kw==386. and drive.peak_torque_nm==465.,"official 992.1 mass/axles/power and seven exact PDK ratios")
	ck(c.get_driven_wheel_shares()==PackedFloat64Array([0,0,.5,.5]),"actual RWD only, no AWD substitution")
	ck(absf(c.get_wheel_radius_m(0)-.339)<.000001 and absf(c.get_wheel_radius_m(2)-.353)<.000001,"real staggered loaded tyre radii")
	var ground:=StaticBody3D.new();var cs:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(35.,2.,1600.);cs.shape=box;ground.add_child(cs);ground.position.y=-1.;root.add_child(ground)
	c.position=Vector3(0,spec.cg+.02,230.);c.collision_layer=16;c.collision_mask=1;c.road_query_mask=1;root.add_child(c)
	var far_count:=mesh_count(c._art.far)
	ck(c._art.far.size()==9 and c._art.near.is_empty() and far_count.x<=37000 and far_count.y<=25,"actual separate far triangle/draw budget "+str(far_count));check_pivots(c)
	c.far_visual(false);var near_count:=mesh_count(c._art.near)
	# The shipped live speed/RPM/fuel dials are three original dashboard
	# overlays. Audit their cost separately; do not silently raise the art budget.
	var gauges:Array=c._art.get("live_panels",[])
	var gauge_count:=mesh_count(gauges)
	ck(gauges.size()==3 and gauge_count==Vector2i(6,3),"three working gauge quads, six triangles in total")
	var authored:=near_count-gauge_count
	ck(c.has_near_visual() and c._art.near.size()==9 and c._art.far.is_empty() and authored==Vector2i(201847,73),"exact original near mesh cost "+str(authored)+" plus live gauge cost "+str(gauge_count));check_pivots(c)
	for i in 3:
		c.far_visual(true);ck(c._art.near.is_empty() and c._art.far.size()==9,"single far tier (no duplicate LOD)");c.far_visual(false);ck(c._art.far.is_empty() and c._art.near.size()==9,"single near tier (no duplicate LOD)")
	check_pivots(c)
	var steering:Node3D=c._art.porsche_steering
	ck(is_instance_valid(steering) and steering.position.distance_to(Porsche.STEERING_CENTRE)<.002,"moving original GT wheel at measured exact center")
	art.update_porsche_steering(c._art,.17)
	ck(steering.basis.get_rotation_quaternion().angle_to(Quaternion(Porsche.STEERING_AXIS.normalized(),-.17*14.1))<.001,"actual visible GT steering rotates at factory centre ratio")
	art.update_porsche_steering(c._art,0.)
	c.set_drive_lamps(1,false)
	var front:=0;var rear:=0
	for e:Dictionary in c._art.porsche_lamps:
		if e.rear:rear+=1
		else:front+=1
		ck(e.material.emission_enabled,"actual optic low/running visible")
	ck(front>0 and rear>0,"actual native front and rear lamp surfaces")
	c.set_drive_lamps(0,true)
	for e:Dictionary in c._art.porsche_lamps:ck(e.material.emission_enabled==e.rear,"brake only illuminates real rear optic")
	c.set_drive_lamps(0,false)
	for e:Dictionary in c._art.porsche_lamps:ck(not e.material.emission_enabled,"parked lamp state can turn off")
	# Same native seat registration policy production district_fleet calls.
	Registry.register(c,Porsche.SEATS)
	ck(Registry.capacity(c)==2 and Registry.valid(c,0) and Registry.valid(c,1),"exact two native registered bucket-seat markers")
	ck(not Registry.valid(c,2) and not Registry.valid(c,3) and not Registry.local(c,2).is_finite(),"native registry rejects fictitious rear seat")
	ck(Registry.exit_candidates(c,0,false,true)==[0,1] and Registry.exit_candidates(c,1,false,true)==[1,0],"Solo blocked-door fallback uses only two actual Porsche doors")
	ck(Registry.exit_candidates(c,1,true,true)==[1] and Registry.exit_candidates(c,2,false,true).is_empty(),"peer passenger exit and invalid rear seat fail safely")
	for i in 2:
		var seat:=Registry.local(c,i);var pts:=SeatConstraint.foot_points(c,i,seat)
		ck(pts.size()==2 and pts[0].x*pts[1].x>0. and pts[0].z<seat.z,"both native seat foot anchors inside assigned side/front footwell")
	c.request_control(0.,1.,0.,true,0.);await ticks(120)
	ck(c.observed().contact_count==4 and c.observed().hold.is_empty(),"four grounded wheels in real native collision environment")
	c.begin_driver_range();await ticks(20);ck(c.driver_range==0,"actual selector starts in Park")
	ck(c.select_driver_range(1),"select Drive with stationary interlock")
	c.request_control(0.,0.,0.,false,0.);await ticks(90)
	ck(absf(c.get_longitudinal_speed_mps())<.16,"no unintended creep in Drive with no accelerator")
	c.request_control(1.,0.,0.,false,0.);var peak:=0.;var gears:={}
	for i in 420:
		await physics_frame
		var o:Dictionary=c.observed();peak=maxf(peak,o.forward_speed_m_s);gears[o.gear]=true
		if not o.hold.is_empty():break
	ck(peak>10. and c.observed().hold.is_empty(),"real acceleration without forced velocity/solver safety hold "+str(peak))
	ck(gears.size()>=2,"actual seven-ratio transmission shifts while driving")
	ck(not c.select_driver_range(-1),"moving vehicle refuses reverse engagement")
	c.sync_visual_wheels(.016);ck(absf(c._art.rolls[2].rotation.x)>.001,"native road telemetry moves rear rotating tyre")
	c.request_control(0.,1.,0.,false,0.);await ticks(390)
	ck(absf(c.get_longitudinal_speed_mps())<.20 and c.observed().engine_running,"native service brake stops without engine stall")
	ck(c.select_driver_range(-1),"stationary reverse selection")
	c.request_control(0.,0.,0.,false,0.);await ticks(60)
	ck(absf(c.get_longitudinal_speed_mps())<.16,"reverse with no accelerator does not creep")
	c.request_control(-.5,0.,0.,false,0.);await ticks(105)
	ck(c.get_longitudinal_speed_mps()<-.5,"actual reverse motion through original drivetrain")
	c.request_control(0.,1.,0.,false,0.);await ticks(200)
	ck(c.select_driver_range(0),"stationary Park range available after reverse")
	c.request_control(1.,0.,0.,false,0.);await ticks(80)
	ck(absf(c.get_longitudinal_speed_mps())<.16,"Park resists accelerator; no fake movement")
	print("PANJ_PORSCHE_NATIVE ",checks-fails,"/",checks," peak_kmh=",peak*3.6," gears=",gears.keys()," near=",near_count," far=",far_count," engine=",Engine.get_version_info().string)
	c.queue_free();ground.queue_free();await process_frame;quit(1 if fails else 0)
