extends SceneTree
## Real solver tests on isolated fixtures. A loaded district and Android GPU
## are not required to reproduce a poisoned recovery anchor at map bounds.
const PlayerScript=preload("res://game/player.gd")
const Rural=preload("res://game/rural_layout.gd")

class InputStub extends Control:
	var wish:=Vector2.ZERO
	func movement()->Vector2:return wish
	func running()->bool:return false
	func travel_speed(walk:float,_run:float)->float:return walk*wish.length()
	func consume_look()->Vector2:return Vector2.ZERO
	func reset_input()->void:wish=Vector2.ZERO

var checks:=0
var failed:=0
var scene:Node3D
var actor:CharacterBody3D
var controls:InputStub
var steps:=0

func _initialize()->void:
	call_deferred("_run")

func ticks(n:int):
	for i in n:await physics_frame

func check(ok:bool,label:String,metrics:Variant=""):
	checks+=1
	if not ok:failed+=1
	print("PASS " if ok else "FAIL ",label," ",metrics)

func fixture(center:Vector3,safe:Vector3,solo:bool,restricted:bool)->void:
	scene=Node3D.new();root.add_child(scene)
	var floor:=StaticBody3D.new();scene.add_child(floor)
	var slab:=CollisionShape3D.new()
	var box:=BoxShape3D.new();box.size=Vector3(8.,1.,10.)
	slab.shape=box;floor.add_child(slab);floor.global_position=center-Vector3.UP*.5
	controls=InputStub.new();scene.add_child(controls)
	actor=PlayerScript.new();actor.controls=controls;actor.district_ground_motion=solo
	actor.water_height=func(_x:float,_z:float)->float:return -INF
	if restricted:
		actor.playable_position=func(p:Vector3)->bool:return absf(p.x)<5. and absf(p.z-7.)<5.
		actor.playable_floor=func(_x:float,_z:float)->float:return 17.
	actor.position=safe+Vector3.UP*.03;actor.last_safe_position=safe
	actor.stepped.connect(func(_p:Vector3,_surface:StringName,_intensity:float):steps+=1)
	scene.add_child(actor);steps=0
	await ticks(30)

func dispose():
	scene.queue_free()
	await process_frame
	await ticks(2)

func _run()->void:
	# A real coast boundary extends two metres beyond the map. A grounded
	# actor can arrive on authored collision there, e.g. at a stream edge.
	var edge:=Rural.BOUNDS.end.x+2.
	await fixture(Vector3(edge,0.,7.),Vector3(edge-.55,0.,7.),false,false)
	check(actor.is_on_floor(),"legacy boundary fixture has actual floor")
	controls.wish=Vector2.RIGHT
	await ticks(65)
	var reported:Vector3=actor.last_safe_position
	check(Rural.contains_position(reported,2.) and Rural.contains_position(actor.global_position,2.),"legacy outward input cannot poison safe checkpoint",[actor.global_position,reported])
	controls.wish=Vector2.LEFT;await ticks(80);controls.wish=Vector2.ZERO;await ticks(15)
	check(actor.is_on_floor() and actor.global_position.x<edge-1.,"legacy can walk inward again",actor.global_position)
	await dispose()

	# LAN/visit and Solo use the relative playable-floor threshold. Support
	# on an incorrectly retained streamed slab below that threshold must
	# never become a new safe anchor, and the stale floor may not produce
	# phantom step events or a fresh jump.
	for solo:bool in [false,true]:
		var label:="Solo" if solo else "LAN/visit"
		await fixture(Vector3(0.,2.,7.),Vector3(0.,2.,7.),solo,true)
		# Current visible fixture floor is 2, outside allowed vertical
		# domain. Switch to a safe real floor at 17 before installing pose.
		scene.get_child(0).position.y=16.5
		actor.global_position=Vector3(0.,17.05,7.)
		actor.last_safe_position=actor.global_position
		actor.velocity=Vector3.ZERO
		await ticks(25)
		check(actor.is_on_floor(),label+" baseline native floor")
		var safe:Vector3=actor.last_safe_position
		# Retain the real low slab for a single solver frame as a streamed
		# recovery fixture. A second valid floor stays under the checkpoint.
		var low:=StaticBody3D.new();var collision:=CollisionShape3D.new()
		var shape:=BoxShape3D.new();shape.size=Vector3(1.5,1.,3.);collision.shape=shape;low.add_child(collision);scene.add_child(low)
		low.global_position=Vector3(3.,1.5,7.)
		await ticks(2)
		actor.global_position=Vector3(3.,2.003,7.)
		actor.velocity=Vector3(.9,-2.,0.);actor.distance_since_step=1.1;actor.coyote_time=.12
		var events:=steps;var jumps:int=actor.jump_count
		await ticks(1)
		check(actor.global_position.distance_to(safe)<.25 and actor.last_safe_position.distance_to(safe)<.01,label+" low-slab recovery retains valid feet",[actor.global_position,actor.last_safe_position])
		check(steps==events and actor.locomotion_speed==0. and actor.distance_since_step==0. and actor.coyote_time==0.,label+" no phantom gait/contact/coyote after recovery",[steps-events,actor.locomotion_speed,actor.distance_since_step,actor.coyote_time])
		await ticks(35)
		check(actor.is_on_floor() and steps==events and actor.jump_count==jumps,label+" fresh contact re-acquired silently")
		actor.request_jump()
		await ticks(80)
		check(actor.is_on_floor() and actor.jump_count==jumps+1 and steps==events+1,label+" deliberate jump still yields exactly one touchdown",[steps-events,actor.jump_count-jumps])
		await dispose()
	print("CODE38_PLAYER_RECOVERY ",checks-failed,"/",checks)
	quit(1 if failed else 0)
