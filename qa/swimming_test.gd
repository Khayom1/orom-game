extends SceneTree
## Actual input and imported skin on a collidable sloping shore. Two translated
## water levels exercise the same physics without fixed-world-altitude shortcuts.
const Player=preload("res://game/player.gd")
const Controls=preload("res://game/touch_controls.gd")
const Visual=preload("res://game/character_visual.gd")
const Motion=preload("res://game/swim_motion.gd")
var world:Node3D
var player:CharacterBody3D
var avatar:Node3D
var controls:Control
var level:=0.0
var checks:Array[Dictionary]=[]
var samples:Array[Dictionary]=[]
var water_events:Array[Dictionary]=[]
var shore:StaticBody3D

func _initialize() -> void:_run.call_deferred()
func frames(count:int) -> void:
	for i in count:await physics_frame
	await process_frame
func check(label:String,ok:bool,detail:Variant="") -> void:
	checks.append({"test":label,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))
func key(code:Key,pressed:bool) -> void:
	var input:=InputEventKey.new();input.physical_keycode=code;input.pressed=pressed
	Input.parse_input_event(input);Input.flush_buffered_events()
func look(angle:float) -> void:
	var button:=InputEventMouseButton.new();button.button_index=MOUSE_BUTTON_RIGHT;button.pressed=true
	Input.parse_input_event(button);Input.flush_buffered_events()
	var input:=InputEventMouseMotion.new();input.button_mask=MOUSE_BUTTON_MASK_RIGHT
	input.relative=Vector2(-angle/.0028,0)
	Input.parse_input_event(input);Input.flush_buffered_events()
	button=InputEventMouseButton.new();button.button_index=MOUSE_BUTTON_RIGHT;button.pressed=false
	Input.parse_input_event(button);Input.flush_buffered_events()
func bed(_x:float,z:float) -> float:return level+clampf(.20+(z-6.0)*.18,-3.0,.20)
func make_shore() -> StaticBody3D:
	var body:=StaticBody3D.new();body.collision_layer=1
	var points:=PackedVector3Array()
	for xi in 32:
		for zi in 48:
			var x:=84.0+xi;var z:=-24.0+zi
			var a:=Vector3(x,bed(x,z),z);var b:=Vector3(x+1,bed(x+1,z),z)
			var c:=Vector3(x,bed(x,z+1),z+1);var d:=Vector3(x+1,bed(x+1,z+1),z+1)
			points.append_array(PackedVector3Array([a,b,d,a,d,c]))
	var shape:=ConcavePolygonShape3D.new();shape.set_faces(points)
	var collision:=CollisionShape3D.new();collision.shape=shape;body.add_child(collision)
	world.add_child(body);return body
func box(at:Vector3,size:Vector3) -> StaticBody3D:
	var body:=StaticBody3D.new();body.position=at
	var collision:=CollisionShape3D.new();var shape:=BoxShape3D.new();shape.size=size
	collision.shape=shape;body.add_child(collision);world.add_child(body);return body
func joint_world(label:String) -> Vector3:
	return avatar.skeleton.global_transform*avatar.skeleton.get_bone_global_pose(avatar.skeleton.find_bone("Bip01 "+label)).origin
func measure() -> Dictionary:
	var hip:=joint_world("L Thigh");var knee:=joint_world("L Calf");var foot:=joint_world("L Foot")
	return {"position":player.position,"velocity":player.velocity,"swimming":player.swimming,"in_water":player.in_water,"grounded":player.is_on_floor(),"head":joint_world("Head").y-level,"eye":player.pivot.global_position.y-level,"pitch":avatar.body.rotation.x,"weight":avatar.swim_pose.weight,"glide":avatar.swim_pose.glide,"clip":avatar.active_clip,"left_hand":joint_world("L Hand"),"upper_leg":hip.distance_to(knee),"lower_leg":knee.distance_to(foot),"bed_clearance":player.position.y-bed(player.position.x,player.position.z),"capsule_alignment":player.collision_shape.global_basis.y.normalized().dot(avatar.body.global_basis.y.normalized())}

func route(elevation:float) -> void:
	level=elevation
	if shore!=null:shore.queue_free();await frames(2)
	shore=make_shore()
	player.position=Vector3(100,bed(100,6)+.03,6);player.reset_motion()
	player.yaw=0;player.pitch=0;player.first_person=false
	player.swim_motion.reset();await frames(30)
	check("supported dry starting shore at "+str(level),player.is_on_floor() and not player.in_water and not player.swimming)
	var baseline:=measure();var entered:=false;var waded:=false;var grounded_swim:=0
	var entry_row:Dictionary={};var max_delta:=0.0;var previous:=player.position
	var prior_entries:int=player.swim_motion.entries;var prior_exits:int=player.swim_motion.exits
	key(KEY_W,true)
	for tick in 820:
		await frames(1)
		var state:=measure()
		max_delta=maxf(max_delta,player.position.distance_to(previous));previous=player.position
		if player.in_water and not player.swimming and player.is_on_floor():waded=true
		if player.swimming and not entered:entered=true;entry_row=state
		if player.swimming and player.is_on_floor():grounded_swim+=1
		if tick%15==0:samples.append(state)
		if player.position.z < -11.7:break
	check("actual forward input wades then automatically swims at "+str(level),waded and entered and not entry_row.is_empty() and float(entry_row.head)>.12,entry_row)
	check("deep swimming moves above actual bed without floor support at "+str(level),player.swimming and not player.is_on_floor() and player.position.y-bed(player.position.x,player.position.z)>.75,{"feet":player.position,"bed":bed(player.position.x,player.position.z),"grounded_swim_samples":grounded_swim})
	check("shore entry has no position teleport at "+str(level),max_delta<.12,max_delta)
	var moving:Array[Dictionary]=[]
	for tick in 55:
		await frames(1);moving.append(measure())
	var surface_ok:=true;var legs_ok:=true;var alignment_ok:=true
	var min_hand:=Vector3(INF,INF,INF);var max_hand:=Vector3(-INF,-INF,-INF)
	for state:Dictionary in moving:
		surface_ok=surface_ok and state.head>.04 and state.head<.48 and state.pitch>.72 and state.clip not in ["walk","stroll","run"]
		legs_ok=legs_ok and absf(state.upper_leg-baseline.upper_leg)<.002 and absf(state.lower_leg-baseline.lower_leg)<.002
		alignment_ok=alignment_ok and state.capsule_alignment>.999
		min_hand=min_hand.min(state.left_hand-state.position);max_hand=max_hand.max(state.left_hand-state.position)
	check("moving head and pitched skin stay at the local surface at "+str(level),surface_ok,moving.back())
	check("actual leg segments keep their imported lengths at "+str(level),legs_ok)
	check("prone collision and visible torso share heading and pitch at "+str(level),alignment_ok)
	check("evaluated free hand produces a coordinated stroke at "+str(level),(max_hand-min_hand).length()>.30,max_hand-min_hand)
	var before_turn:=player.position;look(PI*.5)
	alignment_ok=true
	for tick in 75:
		await frames(1);alignment_ok=alignment_ok and float(measure().capsule_alignment)>.999
	check("real look input turns swimming and its matching capsule at "+str(level),player.position.x<before_turn.x-1.5 and alignment_ok,{"from":before_turn,"to":player.position,"alignment":alignment_ok})
	key(KEY_W,false);await frames(180)
	var idle:=measure()
	check("idle treads at surface with no sinking or bottom walking at "+str(level),player.swimming and not player.is_on_floor() and absf(player.velocity.y)<.035 and Vector2(player.velocity.x,player.velocity.z).length()<.02 and idle.head>.08 and idle.head<.42 and absf(idle.pitch)<.08 and idle.clip not in ["walk","stroll","run"],idle)
	player.first_person=true;await frames(70)
	check("first-person eye follows actual floating head above water at "+str(level),player.pivot.global_position.y>level+.08 and player.pivot.global_position.distance_to(avatar.head_position_world()+Vector3.UP*.065)<.035,{"eye":player.pivot.global_position,"head":avatar.head_position_world()})
	var before_jump:int=player.jump_count;player.request_jump();await frames(8)
	check("jump input cannot launch from deep water at "+str(level),player.jump_count==before_jump and player.swimming)
	look(PI*.5);key(KEY_W,true)
	var restart_min_head:=INF
	var exited:=false;var returned:=false
	for tick in 920:
		await frames(1)
		if tick<90:restart_min_head=minf(restart_min_head,avatar.head_position_world().y-level)
		if not player.swimming and player.in_water:exited=true
		if not player.in_water and player.is_on_floor():returned=true;break
	key(KEY_W,false);await frames(55)
	check("starting a stroke from idle keeps the actual face above water at "+str(level),restart_min_head>.025,restart_min_head)
	check("real return input restores shallow then dry supported locomotion at "+str(level),exited and returned and not player.swimming and player.is_on_floor() and absf(avatar.body.rotation.x)<.015,measure())
	check("one route enters and exits without boundary flicker at "+str(level),player.swim_motion.entries-prior_entries==1 and player.swim_motion.exits-prior_exits==1,{"entries":player.swim_motion.entries-prior_entries,"exits":player.swim_motion.exits-prior_exits})

func _run() -> void:
	root.size=Vector2i(1280,720);world=Node3D.new();root.add_child(world)
	controls=Controls.new();root.add_child(controls)
	player=Player.new();player.controls=controls;player.terrain_height=bed;player.water_bed_height=bed
	player.water_height=func(_x:float,_z:float)->float:return level
	world.add_child(player);avatar=Visual.new();player.add_child(avatar);player.avatar=avatar
	player.stepped.connect(func(at:Vector3,surface:StringName,power:float):
		if player.swimming:water_events.append({"at":at,"water":level,"surface":surface,"power":power}))
	await route(0.0)
	await route(80.0)
	check("actual stroke contacts emit water response at both local elevations",water_events.any(func(row):return absf(row.at.y)<.001) and water_events.any(func(row):return absf(row.at.y-80.0)<.001) and water_events.all(func(row):return row.surface==&"water" and absf(row.at.y-row.water)<.001 and row.power<=.28),{"count":water_events.size()})
	# An overhead deck must not supply the water bed during a brief free fall.
	var bridge:=box(Vector3(100,level+2.5,-10),Vector3(8,.4,6))
	player.position=Vector3(100,level+2.75,-10);player.reset_motion();await frames(40)
	check("dry bridge above deep water remains supported and dry",player.is_on_floor() and not player.in_water and not player.swimming)
	player.position=Vector3(100,level-.98,-10);player.reset_motion();await frames(150)
	check("deep water beneath overhead deck still has actual buoyancy",player.swimming and not player.is_on_floor() and avatar.head_position_world().y>level+.08 and player.position.y<level-.9,measure())
	bridge.queue_free();await frames(2)
	# Test exit hysteresis as a separate mathematical boundary contract; the
	# integrated routes above remain the actual player acceptance evidence.
	var hysteresis:=Motion.new();hysteresis.sample(9.0,7.74,7.8)
	var entered:bool=hysteresis.active
	for depth in [1.20,1.10,1.04]:hysteresis.sample(9.0,9.0-depth,7.8)
	var stable:bool=hysteresis.active;hysteresis.sample(9.0,7.98,7.8)
	check("local depth hysteresis rejects unstable boundary switching",entered and stable and not hysteresis.active and hysteresis.entries==1 and hysteresis.exits==1)
	player.water_height=func(_x:float,_z:float)->float:return -INF
	await frames(90)
	check("removing the actual water field restores gravity and support",not player.in_water and not player.swimming and player.is_on_floor())
	var passed:=checks.all(func(row):return row.passed)
	DirAccess.make_dir_recursive_absolute("res://build")
	FileAccess.open("res://build/swimming-native.json",FileAccess.WRITE).store_string(JSON.stringify({"passed":passed,"checks":checks,"samples":samples,"water_contacts":water_events,"engine":Engine.get_version_info().string,"scope":"Actual native keyboard/look/collision and imported evaluated skin on two translated shore fixtures. Actual full-scene rendering and retained real creek/bridge gates are separate."},"\t"))
	world.queue_free();controls.queue_free();await frames(4)
	print("OROM_SWIMMING_"+("OK" if passed else "FAILED")+" checks="+str(checks.size()));quit(0 if passed else 1)
