extends SceneTree
## Real Godot collision and native player; no external APK/user saved data.
const Spawn=preload("res://game/yozgand/district_spawn.gd")
const Player=preload("res://game/player.gd")
class Land extends Node3D:
	var allowed:=true
	func valid_visit_position(p:Vector3)->bool:return allowed and p.is_finite() and absf(p.x)<30. and absf(p.z)<30.
	func visit_floor_at(_x:float,_z:float)->float:return 0.
var checks:=0
var failed:=0
func ck(ok:bool,msg:String)->bool:
	checks+=1;if not ok:failed+=1
	print("PASS " if ok else "FAIL ",msg);return ok
func ticks(n:int)->void:
	for i in n:await physics_frame
func box(parent:Node3D,size:Vector3,pos:Vector3)->StaticBody3D:
	var b:=StaticBody3D.new();var c:=CollisionShape3D.new();var shape:=BoxShape3D.new();shape.size=size;c.shape=shape;b.add_child(c);parent.add_child(b);b.position=pos;return b
func _initialize()->void:run.call_deferred()
func run()->void:
	var land:=Land.new();root.add_child(land)
	box(land,Vector3(64,1,64),Vector3(0,-.5,0));await ticks(3)
	var probe:=Spawn.new();probe.setup(land)
	var dry:=func(_x:float,_z:float)->float:return -INF
	var wet:=func(_x:float,_z:float)->float:return .5
	var floor:=probe.recovery_floor(Vector3.ZERO,Vector3.ZERO,dry)
	ck(floor.is_finite() and absf(floor.y-.1)<.01,"actual flat ground has a clear vertical recovery corridor")
	var roof:=box(land,Vector3(4,.25,4),Vector3(0,5,0));await ticks(3)
	ck(not probe._recovery_candidate(Vector3.ZERO,Vector2.ZERO,dry).is_finite(),"overhead roof rejects the ten metre drop")
	var other:=probe.recovery_floor(Vector3.ZERO,Vector3.ZERO,dry)
	ck(other.is_finite() and Vector2(other.x,other.z).length()>2.,"search selects nearby clear ground instead of the roof")
	ck(not probe.recovery_floor(Vector3.ZERO,Vector3.ZERO,wet).is_finite(),"flooded destination rejected")
	land.allowed=false;ck(not probe.recovery_floor(Vector3.ZERO,Vector3.ZERO,dry).is_finite(),"no playable domain, no teleport");land.allowed=true
	roof.queue_free();await ticks(3)
	# Real Player physics, not a forced set-to-floor simulation.
	var player:=Player.new();land.add_child(player);player.position=Vector3(0,.12,0)
	player.playable_position=land.valid_visit_position;player.playable_floor=land.visit_floor_at
	await ticks(12)
	ck(player.begin_manual_drop(floor) and absf(player.global_position.y-floor.y-10.)<.001,"native actor starts exactly ten metres above chosen foot position")
	ck(not player.begin_manual_drop(floor),"repeat request denied while airborne")
	player.request_jump();ck(player.jump_buffer==0.,"jump cannot overwrite recovery descent")
	var min_speed:=0.;var fell:=false;var elapsed_ticks:=0
	var accel_samples:Array[float]=[]
	var before_v:=0.
	for i in 140:
		await physics_frame
		elapsed_ticks+=1
		if before_v< -1. and player.velocity.y<before_v:accel_samples.append((before_v-player.velocity.y)*60.)
		before_v=player.velocity.y
		min_speed=minf(min_speed,player.velocity.y)
		fell=fell or not player.is_on_floor()
		if not player.manual_drop_active:break
	ck(fell and min_speed< -12. and player.is_on_floor() and not player.manual_drop_active,"native gravity, physical descent and ground contact")
	var avg_accel:=0.
	for value:float in accel_samples:avg_accel+=value
	avg_accel/=maxi(1,accel_samples.size())
	print("EARTH_GRAVITY measured=",avg_accel," simulated_fall_seconds=",float(elapsed_ticks)/60.," peak_down_m_s=",min_speed)
	ck(accel_samples.size()>35 and absf(avg_accel-9.81)<.08 and elapsed_ticks>=82 and elapsed_ticks<=92,"Earth gravity 9.81 m/s² and approximately 1.43 s ten-metre fall verified")
	ck(absf(player.global_position.y-floor.y)<.16 and absf(player.global_position.x-floor.x)<.02,"landing remains on real selected floor")
	land.queue_free();await ticks(3)
	# Actual title -> actual primary in-game menu -> recovery.
	if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))!=OK:quit(2);return
	for i in 120:
		await process_frame
		if is_instance_valid(current_scene):break
	var main:=current_scene
	if not is_instance_valid(main):quit(2);return
	var solo:=main.find_child("SoloButton",true,false) as Button
	if solo==null:quit(2);return
	solo.pressed.emit()
	for i in 4400:
		await physics_frame
		if is_instance_valid(main.session) and not main._loading and main.mount_stage=="ready":break
	if not ck(is_instance_valid(main.session) and main.mount_stage=="ready","actual title mounts Solo world"):quit(1);return
	var s:CanvasLayer=main.session;var actor:CharacterBody3D=s.visitor
	var hud:Control=s.visit_controls
	await ticks(2)
	var centers:Dictionary=hud.action_centers()
	if not ck(centers.has(&"recovery_drop") and centers[&"recovery_drop"].y<100. and hud._action_at(centers[&"recovery_drop"])==&"recovery_drop","actual top HUD offers the icon-only recovery action"):quit(1);return
	ck(s.options_rows.get_node_or_null("RecoveryDrop")==null,"old textual menu button removed")
	# Real touch recognizer: leaving the icon during a drag does not rescue.
	var finger:=InputEventScreenTouch.new();finger.index=19;finger.position=centers[&"recovery_drop"];finger.pressed=true
	hud._input(finger)
	var drag:=InputEventScreenDrag.new();drag.index=19;drag.position=finger.position+Vector2(140,120)
	hud._input(drag)
	finger.position=drag.position;finger.pressed=false;hud._input(finger);await ticks(2)
	ck(not actor.manual_drop_active,"dragged-away icon touch does not relocate the player")
	finger.position=centers[&"recovery_drop"];finger.pressed=true;hud._input(finger)
	await ticks(1)
	ck(not actor.manual_drop_active,"icon presses do not recover until released")
	finger.pressed=false;hud._input(finger)
	await ticks(2)
	ck(actor.manual_drop_active and absf(actor.global_position.y-actor.last_safe_position.y-10.)<.13 and not s.options_panel.visible,"actual top icon queues ten metre recovery")
	ck(not hud.action_centers().has(&"recovery_drop"),"repeat icon recovery unavailable while falling")
	var saved:Dictionary=s.capture_solo_checkpoint(&"panj")
	var safe:Vector3=preload("res://game/yozgand/district_solo_checkpoint.gd").vector(saved.get("foot",[]))
	var velocity:Vector3=preload("res://game/yozgand/district_solo_checkpoint.gd").vector(saved.get("velocity",[]))
	ck(safe.is_finite() and safe.distance_to(actor.last_safe_position)<.02 and velocity==Vector3.ZERO and not saved.get("crouching",true),"save during recovery records checked ground, not airborne pose")
	var minimum:=0.;var air:=false
	for i in 180:
		await physics_frame
		minimum=minf(minimum,actor.velocity.y)
		air=air or not actor.is_on_floor()
		if not actor.manual_drop_active:break
	ck(air and minimum< -8. and actor.is_on_floor() and not actor.manual_drop_active and s.world.valid_visit_position(actor.global_position),"actual mounted world recovery lands using native physics")
	ck(not s.fleet.aboard and actor.enabled and s.viewport.get_camera_3d()==actor.camera,"recovery preserves player ownership, walking camera and controls")
	print("CODE38_RECOVERY ",checks-failed,"/",checks)
	quit(1 if failed else 0)
