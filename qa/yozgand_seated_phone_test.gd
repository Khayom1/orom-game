extends SceneTree
## Use the actual title, fleet-door prompt and normal touchscreen action handlers.
var checks:=0
var failed:=0
func _initialize()->void:run.call_deferred()
func verify(value:bool,label:String,extra:Variant="")->void:
	checks+=1
	if not value:
		failed+=1
		printerr("FAIL ",label," ",extra)
func ticks(n:int)->void:
	for _i in n:await physics_frame
func exercise(s:CanvasLayer,expected:Camera3D,label:String)->void:
	var c:Control=s.visit_controls
	var h:Node=s.handset
	verify(c.action_centers().has(&"phone") and c.action_centers().has(&"camera"),label+" both controls reachable")
	c._activate(&"phone")
	await ticks(65)
	var p:Node3D=h.phone
	if not is_instance_valid(p):
		verify(false,label+" phone exists")
		return
	verify(p.is_open and p.model.visible and p.hold_weight>.99,label+" actual handset visibly out")
	verify(not h._focus_requested and not p.focus_mode and not c.phone_focus and s.viewport.get_camera_3d()==expected,label+" remains on driving/walking view after completed draw")
	var a:Node3D=s.visitor.avatar
	var grasp:bool=a.phone_contact_ready(p.hand_target(),p.model.global_transform)
	var rig:Skeleton3D=a.skeleton
	var wrist:Vector3=rig.global_transform*rig.get_bone_global_pose(rig.find_bone("Bip01 R Hand")).origin
	verify(grasp,label+" evaluated fingers meet phone",[a._phone_weight,wrist.distance_to(p.hand_target()),p.model.global_position,a.phone_head_frame().origin])
	c._activate(&"camera")
	await ticks(18)
	verify(p.focus_mode and c.phone_focus and s.viewport.get_camera_3d()==p.focus_camera,label+" camera button explicitly opens handset camera")
	verify(c.action_centers().has(&"camera") and c.action_centers().has(&"phone"),label+" can leave or pocket")
	c._activate(&"camera")
	await ticks(4)
	verify(p.is_open and not p.focus_mode and not c.phone_focus and s.viewport.get_camera_3d()==expected,label+" same native viewpoint returns, still held")
	c._activate(&"camera")
	await ticks(6)
	c._activate(&"phone")
	await ticks(55)
	verify(not p.is_open and not p.focus_mode and not p.model.visible and not c.phone_focus and s.viewport.get_camera_3d()==expected,label+" pocket from focus restores original view and releases controls")
func run()->void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await process_frame;await process_frame
	var solo:=current_scene.find_child("SoloButton",true,false) as Button
	if solo==null:quit(2);return
	solo.pressed.emit()
	await process_frame;await process_frame
	var s:CanvasLayer
	for _i in 1200:
		await physics_frame
		s=current_scene.get("session")
		if is_instance_valid(s) and is_instance_valid(s.fleet) and s.fleet.parking_ready and s.visit_controls.enabled:break
	if not is_instance_valid(s) or not is_instance_valid(s.fleet) or not s.fleet.parking_ready:quit(2);return
	var f:Node3D=s.fleet
	var actor:CharacterBody3D=s.visitor
	var c:Control=s.visit_controls
	await exercise(s,actor.camera,"walking external")
	c._activate(&"camera")
	await ticks(4)
	await exercise(s,actor.camera,"walking first-person")
	for seat:int in [0,2]:
		var car:RigidBody3D=f.cars[0] if seat==0 else f.cars.back()
		var target:Vector3=f.door_position(car,seat)
		target.y=s.world.visit_floor_at(target.x,target.z)+.055
		actor.global_position=target;actor.last_safe_position=target;actor.velocity=Vector3.ZERO
		await ticks(6)
		c._activate(&"context")
		await ticks(5)
		var label:="driver" if seat==0 else "passenger"
		verify(f.aboard and f.current==car and f.seat_index==seat,label+" boarded via actual door")
		if not f.aboard:continue
		await exercise(s,f.camera,label+" exterior")
		c._activate(&"camera")
		await ticks(4)
		verify(f._interior,label+" cockpit selected")
		await exercise(s,f.camera,label+" cockpit")
		verify(f._interior and f.aboard and f.seat_index==seat,label+" cockpit and seat survive pocket")
		c._activate(&"phone");c._activate(&"camera")
		await ticks(2)
		s.handset._notification(MainLoop.NOTIFICATION_APPLICATION_PAUSED)
		await ticks(55)
		verify(not s.handset.is_out() and not s.handset._focus_requested and s.viewport.get_camera_3d()==f.camera,label+" pause cancels pending fast focus")
		s.handset._notification(MainLoop.NOTIFICATION_APPLICATION_RESUMED)
		c._activate(&"exit_vehicle")
		await ticks(8)
		verify(not f.aboard and s.viewport.get_camera_3d()==actor.camera,label+" walking camera after exit")
	print("YOZGAND_SEATED_PHONE ",checks-failed,"/",checks)
	current_scene.queue_free();await process_frame;await process_frame
	quit(1 if failed else 0)
