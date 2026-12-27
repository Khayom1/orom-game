extends "res://qa/yozgand_sidearm_touch_test.gd"
## Real touch title / jump, real movement input, native character solver.
## Two actual village streets plus one raised, controlled QA ramp/flat platform.
var actor:CharacterBody3D
var samples:=0
var map_lookup:Callable
func observe_surface(at_pos:Vector3)->StringName:
	samples+=1
	return map_lookup.call(at_pos)
func key(code:Key,down:bool)->void:
	var e:=InputEventKey.new()
	e.physical_keycode=code;e.keycode=code;e.pressed=down
	Input.parse_input_event(e);Input.flush_buffered_events()
func ticks(n:int)->void:
	for i in n:await physics_frame
func place(pos:Vector3)->void:
	actor.reset_motion();actor.global_position=pos;actor.last_safe_position=pos
	actor.yaw=0.;s.world.set_visit_focus(pos)
	await ticks(45)
func floor_box(center:Vector3,angle:float)->StaticBody3D:
	var b:=StaticBody3D.new();var solid:=CollisionShape3D.new()
	var shape:=BoxShape3D.new();shape.size=Vector3(10.,.5,26.)
	solid.shape=shape;b.add_child(solid);s.world.add_child(b)
	b.global_position=center;b.rotation.x=deg_to_rad(angle)
	return b
func street(at:Vector2,expected:StringName)->float:
	var y:float=s.world.visit_floor_at(at.x,at.y)
	await place(Vector3(at.x,y+.45,at.y))
	check(actor.is_on_floor(),"authored street supports the avatar "+str(expected))
	key(KEY_S,true);await ticks(7)
	var speed:=Vector2(actor.velocity.x,actor.velocity.z).length()
	check(actor.footing_kind==expected,"actual map contact "+str(expected)+" ("+str(actor.footing_kind)+")")
	key(KEY_S,false);await ticks(28)
	return speed
func grade(center:Vector3,code:Key)->float:
	await place(center+Vector3.UP*.8)
	key(code,true);await ticks(40)
	var pace:=Vector2(actor.velocity.x,actor.velocity.z).length()
	check(actor.is_on_floor() and actor.get_floor_normal().y<.96,"continuous native slope support")
	key(code,false);await ticks(26)
	return pace
func peak_recovery(anchor:Vector3,height:float)->float:
	actor.global_position=anchor+Vector3.UP*height;actor.velocity=Vector3.ZERO
	await ticks(3);var peak:=0.
	for i in 85:
		await ticks(1)
		peak=maxf(peak,float(actor.landing_recovery))
	return peak
func run()->void:
	if FileAccess.file_exists("user://district-start.cfg"):quit(2);return
	root.size=Vector2i(1280,720);change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(5);game=current_scene
	if not check(await title_button("SoloButton") and await mount(),"stock Solo via title touch"):await finish();return
	actor=s.visitor
	check(actor.district_ground_motion and actor.footing_surface_at.is_valid(),"active Solo bind and map material resolver")
	map_lookup=actor.footing_surface_at
	actor.footing_surface_at=observe_surface
	var paved:=await street(Vector2(-203.295,389.95),&"paving")
	var loose:=await street(Vector2(-162.25,45.465),&"gravel")
	check(paved>loose*1.19 and loose>.4,"paving accelerates sooner than loose gravel")
	var rest_samples:=samples
	await ticks(90)
	check(samples==rest_samples,"no extra map classifications while resting")
	s.district_sound.set_enabled(false)
	var muted:=await street(Vector2(-162.25,45.465),&"gravel")
	check(absf(muted-loose)<.02,"muting district sound does not alter traction")
	s.district_sound.set_enabled(true)
	var anchor:=actor.global_position+Vector3.UP*8.
	var floor1:=floor_box(anchor,20.)
	var up:=await grade(anchor,KEY_W);var down:=await grade(anchor,KEY_S)
	check(up>1.3 and down>up*1.12,"uphill pace is lower than downhill")
	floor1.rotation.x=0.;await place(anchor+Vector3.UP*1.)
	key(KEY_W,true);key(KEY_SHIFT,true);await ticks(28)
	var pre:=Vector2(actor.velocity.x,actor.velocity.z).length()
	touch(&"jump");await ticks(7);key(KEY_W,false);key(KEY_SHIFT,false)
	var launch_y:=actor.global_position.y
	await ticks(12)
	var coast:=Vector2(actor.velocity.x,actor.velocity.z).length()
	check(not actor.is_on_floor() and actor.global_position.y>launch_y and coast>pre*.95,"releasing movement mid-jump preserves momentum")
	key(KEY_S,true);await ticks(7)
	check(actor.velocity.z<-.6*pre,"opposite input cannot instantly reverse an airborne run")
	key(KEY_S,false);await ticks(60)
	check(actor.is_on_floor() and Vector2(actor.velocity.x,actor.velocity.z).length()<.03,"ground brakes bring released actor to rest")
	var light:float=await peak_recovery(anchor,3.)
	check(light>0. and light<.05 and actor.landing_recovery==0. and actor.is_on_floor(),"three-metre light landing recovers and settles")
	var peak:float=await peak_recovery(anchor,4.)
	check(peak>.05 and peak>light and actor.landing_recovery==0. and actor.is_on_floor(),"higher firm landing recovery starts and decays without input lock")
	check(not actor.in_water and not actor.swimming and not is_finite(actor.water_surface_at(anchor.x,anchor.z)),"inland runoff is not swim water")
	print("GROUND_METRICS paved=",paved," gravel=",loose," uphill=",up," downhill=",down," jump_start=",pre," coast=",coast," recovery_s=",peak)
	await leave()
	game.lan.bind_address="127.0.0.1";game.lan.session_port=28979
	if check(await title_button("FriendButton") and await title_button("HostButton") and await title_button("LobbyStartButton") and await mount(),"stock loopback host boots separately"):
		check(s.lan_role=="host" and s.visitor.district_ground_motion and s.visitor.footing_surface_at.is_valid(),"room uses the same authored map material and native motion as Solo")
	print("SOLO_GROUND ",checks-failures,"/",checks)
	await finish()
