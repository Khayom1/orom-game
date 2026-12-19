extends "res://qa/yozgand_sidearm_touch_test.gd"
## Real title and touch path. Two QA-only objects place a predictable authored
## opt-in receiver and a normal solid in the stock avatar's independent space.
const PUNCH := &"solo_punch"
class Witness extends StaticBody3D:
	var received:=0
	func apply_solo_impact(source:StringName,direction:Vector3,strength:float)->bool:
		if source==&"punch" and is_equal_approx(direction.length(),1.) and is_equal_approx(strength,.35):received+=1
		return true

func fixture(body:StaticBody3D,point:Vector3)->void:
	var col:=CollisionShape3D.new()
	var box:=BoxShape3D.new()
	box.size=Vector3(.22,.30,.22)
	col.shape=box
	body.add_child(col)
	s.world.add_child(body)
	body.global_position=point

func run()->void:
	if FileAccess.file_exists("user://district-start.cfg"):quit(2);return
	root.size=Vector2i(1280,720)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(5);game=current_scene
	if not check(await title_button("SoloButton") and await mount(),"real title touch starts Solo"):await finish();return
	prop=s.sidearm
	var actor:CharacterBody3D=s.visitor
	var hand:Node3D=actor.avatar
	if not actor.first_person:touch(&"camera")
	actor.pitch=0.;await frames(40)
	var direction:Vector3=Vector3.FORWARD.rotated(Vector3.UP,actor.yaw)
	var anchor:Vector3=actor.global_position+Vector3.UP*1.21
	if not check(c.action_centers().has(PUNCH) and not c.action_centers().has(FIRE),"empty hand uses one icon in shared action slot"):await finish();return
	var witness:=Witness.new()
	witness.add_to_group(&"orom_solo_reactive")
	fixture(witness,anchor+direction*.68)
	await frames(2)
	var button:=at(PUNCH)
	screen(button,true);screen(button,false,2,true);await frames(30)
	check(not prop.punch.active() and witness.received==0,"cancelled tap does not gesture")
	screen(button,true)
	var drag:=InputEventScreenDrag.new();drag.index=2;drag.position=button-Vector2(200,0)
	Input.parse_input_event(drag);Input.flush_buffered_events();screen(drag.position,false)
	await frames(30);check(witness.received==0,"drag-off releases no action")
	var block:=StaticBody3D.new()
	fixture(block,anchor+direction*.40);await frames(3)
	touch(PUNCH);await frames(12)
	check(prop.punch.active() and hand.solo_punch_weight>.1 and hand.solo_punch_target.is_finite(),"on-foot hand pose progresses")
	check(witness.received==0,"ordinary scenery blocks nearby reactive prop")
	block.queue_free();await frames(26)
	touch(PUNCH);touch(PUNCH);await frames(33)
	check(witness.received==1 and not prop.punch.active() and hand.solo_punch_weight==0. and not prop.is_physics_processing(),"two taps during one gesture produce one interaction; hand/controller rest")
	witness.global_position=anchor+direction*2.
	await frames(2);touch(PUNCH);await frames(32)
	check(witness.received==1,"out-of-reach scenery remains unchanged")
	witness.global_position=anchor+direction*.68;await frames(3)
	touch(PUNCH);await frames(2);s._show_options(true);await frames(24)
	check(witness.received==1 and hand.solo_punch_weight==0. and not prop.punch.active(),"menu cancels contact and animation")
	s._show_options(false);await frames(4)
	touch(PUNCH);await frames(2);touch(ICON);await frames(42)
	check(witness.received==1 and not c.action_centers().has(PUNCH) and c.action_centers().has(FIRE),"equip cancels unarmed interaction and swaps its icon")
	touch(ICON);await phase_is(HIDDEN)
	touch(PUNCH);await frames(2);touch(&"phone");await frames(25)
	check(witness.received==1 and not prop.punch.active() and not c.action_centers().has(PUNCH),"handset blocks overlaps and delayed contact")
	print("SOLO_PUNCH_QA ",checks-failures,"/",checks)
	await finish()
