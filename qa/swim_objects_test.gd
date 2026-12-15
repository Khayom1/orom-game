extends SceneTree
## Real assembled main + native input: deep-water transitions retain ownership,
## finish the phone pocket gesture and release a finite stone only on input.
const Scene=preload("res://game/main.tscn")
var game:Node3D
var checks:Array[Dictionary]=[]
var contacts:Array[Dictionary]=[]
var observations:Array[Dictionary]=[]
var stone:RigidBody3D
func _initialize()->void:run.call_deferred()
func ticks(count:int)->void:
	for i in count:await physics_frame;await process_frame
func key(code:Key,pressed:bool)->void:
	var event:=InputEventKey.new();event.physical_keycode=code;event.pressed=pressed
	Input.parse_input_event(event);Input.flush_buffered_events()
func press(code:Key)->void:key(code,true);key(code,false)
func touch_move(pressed:bool)->void:
	var event:=InputEventScreenTouch.new();event.index=42
	event.position=Vector2(250,560);event.pressed=pressed
	Input.parse_input_event(event);Input.flush_buffered_events()
	if pressed:
		var drag:=InputEventScreenDrag.new();drag.index=42;drag.position=Vector2(250,475)
		Input.parse_input_event(drag);Input.flush_buffered_events()
func check(label:String,ok:bool,detail:Variant="")->void:
	checks.append({"test":label,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))
func shore()->void:
	game.player.position=Vector3(4,game._walk_height(4,7)+.04,7)
	game.player.reset_motion();game.player.yaw=0;game.player.pitch=-.12
	game.player.first_person=false
	await ticks(40)
func swim_out(touching:=false)->bool:
	if touching:touch_move(true)
	else:key(KEY_W,true)
	for i in 1500:
		await ticks(1)
		if game.player.swimming and game.player.position.z< -11.5:return true
	return false
func contact(action:String,phase:String)->void:
	if phase=="contact" and action in ["pickup","place","throw"]:
		contacts.append({"action":action,"stone_held":stone.held,"speed":stone.linear_velocity.length(),"position":stone.position})
func run()->void:
	Engine.max_fps=0;root.size=Vector2i(1280,720)
	game=Scene.instantiate();game.inspection=true;root.add_child(game)
	game.frame_sampling_active=false;Engine.max_fps=0
	await shore()
	var phone:Node3D=game.products.phone
	press(KEY_P);await ticks(42)
	check("normal phone input opens the held handset on shore",phone.is_open and phone.model.visible and phone.grip_weight>.99)
	var reached:bool=await swim_out(true)
	check("a real held joystick walks the phone user into deep swimming",reached and not game.player.is_on_floor(),game.player.position)
	await ticks(45)
	check("water entry finishes the normal pocket gesture and frees controls",not phone.is_open and not phone.focus_mode and not phone.model.visible and phone.grip_weight==0 and game.player.enabled)
	check("automatic pocketing preserves the original movement finger",game.controls.movement_finger==42 and game.controls.movement().length()>.9)
	check("actual deep swimming hides jump and phone while preserving camera",not game.controls.action_centers().has(&"jump") and not game.controls.action_centers().has(&"phone") and game.controls.action_centers().has(&"camera"))
	var jumps_before:int=game.player.jump_count
	press(KEY_SPACE);press(KEY_P);await ticks(5)
	check("unavailable swim shortcuts neither jump nor reopen the handset",game.player.jump_count==jumps_before and game.player.jump_buffer==0.0 and not phone.is_open and game.controls.movement_finger==42)
	touch_move(false);await ticks(100)
	check("pocketing leaves the actual body and eye above the water",game.player.avatar.head_position_world().y>game.player.water_level+.04 and game.player.camera.global_position.y>game.player.water_level+.04)
	key(KEY_S,true)
	for i in 1500:
		await ticks(1)
		if not game.player.swimming and game.player.position.z>7:break
	key(KEY_S,false);await ticks(30)
	check("continuous physical return restores on-shore jump and phone",not game.player.swimming and game.player.is_on_floor() and game.player.position.z>7 and game.controls.action_centers().has(&"jump") and game.controls.action_centers().has(&"phone"),game.player.position)
	var jump_touch:=InputEventScreenTouch.new();jump_touch.index=43
	jump_touch.position=game.controls.action_centers().get(&"jump",Vector2.ZERO);jump_touch.pressed=true
	Input.parse_input_event(jump_touch);Input.flush_buffered_events()
	await ticks(12)
	check("fresh restored shore button produces one actual airborne jump",game.player.jump_count==jumps_before+1 and not game.player.is_on_floor() and not game.player.swimming,game.player.position)
	jump_touch=InputEventScreenTouch.new();jump_touch.index=43;jump_touch.pressed=false
	Input.parse_input_event(jump_touch);Input.flush_buffered_events();await ticks(60)
	# A disclosed second shore staging starts a separate actual finite pickup.
	await shore()
	press(KEY_P);await ticks(42);touch_move(true);await ticks(2)
	press(KEY_C);press(KEY_C);await ticks(4)
	check("entering Phone Focus still cancels movement ownership",phone.focus_mode and game.controls.movement_finger==-1 and not game.player.enabled and game.controls.movement()==Vector2.ZERO)
	press(KEY_P);await ticks(38)
	check("leaving Phone Focus never revives a stale movement finger",not phone.focus_mode and game.player.enabled and game.controls.movement_finger==-1 and game.controls.movement()==Vector2.ZERO)
	touch_move(false)
	stone=game.stones.get_child(12);stone.freeze=true
	stone.linear_velocity=Vector3.ZERO;stone.angular_velocity=Vector3.ZERO
	stone.position=Vector3(4.12,game._walk_height(4.12,6.3)+.065,6.3)
	game.player.first_person=true;game.player.pitch=-1.10;await ticks(45)
	var direction:Vector3=stone.position-game.player.camera.global_position
	game.player.yaw=atan2(-direction.x,-direction.z)
	game.player.pitch=clampf(asin(direction.normalized().y),-1.18,.68)
	await ticks(20);game.interaction.refresh_context()
	check("actual gaze selects an original reachable finite stone",game.interaction.target==stone and game.interaction.action==&"pickup")
	game.player.avatar.action_event.connect(contact)
	press(KEY_E);await ticks(70)
	check("explicit pickup acquires that same body once",game.interaction.held==stone and stone.held and contacts.size()==1,contacts)
	game.player.first_person=false;game.player.yaw=0;game.player.pitch=-.12
	reached=await swim_out()
	var max_gap:=0.0
	var min_head:=INF
	var relative_left:Array[Vector3]=[]
	for i in 120:
		await ticks(1)
		max_gap=maxf(max_gap,stone.global_position.distance_to(game.interaction.hand_transform().origin))
		min_head=minf(min_head,game.player.avatar.head_position_world().y-game.player.water_level)
		var rig:Skeleton3D=game.player.avatar.skeleton
		var hand:Vector3=rig.global_transform*rig.get_bone_global_pose(rig.find_bone("Bip01 L Hand")).origin
		relative_left.append(hand-game.player.position)
		if i%12==0:observations.append({"stone":stone.position,"body":game.player.position,"gap":max_gap,"head_above":min_head})
	key(KEY_W,false)
	var hand_span:=0.0
	for point:Vector3 in relative_left:hand_span=maxf(hand_span,point.distance_to(relative_left[0]))
	check("entering water never drops or duplicates the carried stone",reached and game.interaction.held==stone and stone.held and game.stones.get_child_count()==16 and contacts.size()==1)
	check("swimming retains evaluated palm contact and surface buoyancy",max_gap<.006 and min_head>.04,{"max_gap":max_gap,"min_head_above":min_head})
	check("the free left arm still performs real swimming strokes",hand_span>.25,hand_span)
	await ticks(70);game.player.pitch=.03
	press(KEY_E);await ticks(55)
	var throws:Array=contacts.filter(func(row):return row.action=="throw")
	check("only explicit throw releases once with physical launch momentum",throws.size()==1 and throws[0].speed>10 and game.interaction.held==null and not stone.held and not stone.freeze,throws)
	check("release preserves swimming and original finite stone count",game.player.swimming and game.stones.get_child_count()==16 and game.player.enabled)
	var ok:bool=checks.all(func(row):return row.passed)
	FileAccess.open("res://build/swim-objects.json",FileAccess.WRITE).store_string(JSON.stringify({"passed":ok,"checks":checks,"contacts":contacts,"observations":observations,"engine":Engine.get_version_info().string,"scope":"Real main scene and ordinary input after two disclosed shore fixtures; numerical contact/ownership checks, not auditory or image acceptance."},"\t"))
	game.soundscape.shutdown();phone.music.stop();phone.music.stream=null
	while not game.soundscape.playbacks_retired():await process_frame
	game.queue_free();await ticks(8)
	print("OROM_SWIM_OBJECTS_OK" if ok else "OROM_SWIM_OBJECTS_FAILED");quit(0 if ok else 1)
