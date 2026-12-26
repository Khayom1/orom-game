extends SceneTree
## Real imported skin + CharacterBody collision under keyboard input. Pose checks
## measure actual evaluated joints, not only the pose helper's own phase labels.
const Player=preload("res://game/player.gd")
const Controls=preload("res://game/touch_controls.gd")
const Visual=preload("res://game/character_visual.gd")
var world:Node3D
var player:CharacterBody3D
var controls:Control
var avatar:Node3D
var checks:Array[Dictionary]=[]
var contacts:Array[Dictionary]=[]
var samples:Array[Dictionary]=[]

func _initialize() -> void:_run.call_deferred()
func frames(count:int) -> void:
	for i in count:await physics_frame
	await process_frame
func check(label:String,ok:bool,detail:Variant="") -> void:
	checks.append({"test":label,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))
func key(code:Key,pressed:bool) -> void:
	var event:=InputEventKey.new();event.physical_keycode=code;event.pressed=pressed
	Input.parse_input_event(event);Input.flush_buffered_events()
func box(at:Vector3,size:Vector3) -> StaticBody3D:
	var node:=StaticBody3D.new();node.position=at
	var collider:=CollisionShape3D.new();var shape:=BoxShape3D.new();shape.size=size
	collider.shape=shape;node.add_child(collider);world.add_child(node);return node
func joint(label:String) -> Vector3:
	return avatar.skeleton.get_bone_global_pose(avatar.skeleton.find_bone("Bip01 "+label)).origin
func measure() -> Dictionary:
	var hip:=joint("L Thigh");var knee:=joint("L Calf");var foot:=joint("L Foot")
	var segment:=foot-hip
	var nearest:=hip+segment*clampf((knee-hip).dot(segment)/maxf(segment.length_squared(),.0001),0,1)
	return {"position":player.position,"velocity":player.velocity,"phase":str(avatar.jump_phase),"grounded":player.is_on_floor(),"pelvis_y":joint("Pelvis").y,"knee_bend_m":knee.distance_to(nearest),"upper_length":hip.distance_to(knee),"lower_length":knee.distance_to(foot),"right_elbow_height":joint("R Forearm").y,"right_shoulder_height":joint("R UpperArm").y,"right_hand_height":joint("R Hand").y,"compression":avatar.jump_pose.compression}

func _run() -> void:
	root.size=Vector2i(1280,720)
	world=Node3D.new();root.add_child(world)
	box(Vector3(0,-.5,0),Vector3(90,1,90))
	controls=Controls.new();root.add_child(controls)
	player=Player.new();player.controls=controls;player.position=Vector3(0,.04,0)
	player.terrain_height=func(_x:float,_z:float)->float:return 0.0
	player.water_height=func(_x:float,_z:float)->float:return -INF
	world.add_child(player)
	avatar=Visual.new();player.add_child(avatar);player.avatar=avatar
	controls.action_requested.connect(func(action:StringName):
		if action==&"jump":player.request_jump())
	player.stepped.connect(func(at:Vector3,surface:StringName,power:float):
		contacts.append({"position":at,"surface":str(surface),"intensity":power,"grounded":player.is_on_floor(),"phase":str(avatar.jump_phase)}))
	await frames(25)
	check("fixture uses physical ground and actual imported skin",player.is_on_floor() and avatar.ready_for_animation)
	var rest:=measure();var origin:=player.position;var before_count:int=player.jump_count
	contacts.clear();key(KEY_SPACE,true)
	for tick in 78:
		await frames(1)
		var row:=measure();row.tick=tick;samples.append(row)
		if tick==1:key(KEY_SPACE,false)
		if tick==16:key(KEY_SPACE,true) # A second genuine input while airborne.
		if tick==17:key(KEY_SPACE,false)
	var phases:Array[String]=[];var max_y:=origin.y;var max_bend:=0.0;var min_hips:float=rest.pelvis_y
	var max_compression:=0.0;var first_air:=-1;var lengths_stable:=true;var arms_below_shoulders:=true
	for row:Dictionary in samples:
		if row.phase not in phases:phases.append(row.phase)
		max_y=maxf(max_y,row.position.y);max_bend=maxf(max_bend,row.knee_bend_m)
		if row.grounded:min_hips=minf(min_hips,row.pelvis_y)
		if row.phase=="landing":max_compression=maxf(max_compression,row.compression)
		if not row.grounded and first_air<0:first_air=int(row.tick)
		lengths_stable=lengths_stable and absf(row.upper_length-rest.upper_length)<.0015 and absf(row.lower_length-rest.lower_length)<.0015
		if row.phase in ["rising","apex","falling"]:arms_below_shoulders=arms_below_shoulders and row.right_elbow_height<row.right_shoulder_height-.045 and row.right_hand_height<row.right_shoulder_height+.02
	check("real input preloads on supported ground then launches within 50 ms",phases.has("anticipation") and first_air>=1 and first_air<=3,{"first_air_tick":first_air,"phases":phases})
	check("one input jump has human-scale rise under Earth gravity and returns to ground",max_y-origin.y>.47 and max_y-origin.y<.61 and player.is_on_floor() and absf(player.position.y-origin.y)<.025,{"rise_m":max_y-origin.y,"final":player.position})
	check("airborne repeat input cannot produce a second jump",player.jump_count==before_count+1,player.jump_count-before_count)
	check("evaluated hips compress while supported instead of teleporting the body",float(rest.pelvis_y)-min_hips>.07,{"hip_compression_m":float(rest.pelvis_y)-min_hips})
	check("evaluated knees flex rather than twisting straight calves",max_bend>.13,max_bend)
	check("procedural solve preserves both evaluated leg segment lengths",lengths_stable)
	check("airborne elbows stay below shoulders without rigid raised wings",arms_below_shoulders)
	check("actual descent progresses through apex falling landing and recovery",phases.has("rising") and phases.has("apex") and phases.has("falling") and phases.has("landing") and str(avatar.jump_phase)=="grounded",phases)
	check("real impact produces bounded crouch and exactly one landing sound",max_compression>.045 and contacts.size()==1 and contacts[0].grounded and contacts[0].phase=="landing" and float(contacts[0].intensity)>.35,{"compression_m":max_compression,"events":contacts})
	# Running momentum must remain governed by CharacterBody, not bone motion.
	key(KEY_W,true);key(KEY_SHIFT,true);await frames(28)
	var running_origin:=player.position;before_count=player.jump_count
	key(KEY_SPACE,true);await frames(2);key(KEY_SPACE,false)
	await frames(48);key(KEY_W,false);key(KEY_SHIFT,false);await frames(20)
	check("run jump retains input-driven horizontal momentum and support",player.jump_count==before_count+1 and player.position.distance_to(running_origin)>3.7 and player.is_on_floor(),{"travel_m":player.position.distance_to(running_origin),"position":player.position})
	# Low ceiling forces an earlier collision-controlled landing, no animation teleport.
	player.position=Vector3(12,.03,0);player.reset_motion();await frames(14)
	var ceiling:=box(Vector3(12,2.27,0),Vector3(4,.20,4));await frames(3)
	origin=player.position;max_y=origin.y;key(KEY_SPACE,true);await frames(2);key(KEY_SPACE,false)
	for tick in 55:
		await frames(1);max_y=maxf(max_y,player.position.y)
	check("ceiling collision shortens the real trajectory and recovers",max_y-origin.y>.15 and max_y-origin.y<.49 and player.is_on_floor() and str(avatar.jump_phase)=="grounded",max_y-origin.y)
	ceiling.queue_free();await frames(3)
	# A queued action must not escape a real pause/input reset.
	before_count=player.jump_count;key(KEY_SPACE,true);player.reset_motion();key(KEY_SPACE,false)
	await frames(12)
	check("input reset cancels an uncommitted jump preload",player.jump_count==before_count and player.is_on_floor() and player.jump_preparation==0)
	player.enabled=false;player.request_jump();await frames(5);player.enabled=true;await frames(10)
	check("disabled locomotion cannot queue a delayed jump",player.jump_count==before_count and player.is_on_floor())
	# Buffered landing input is useful, but still fires only once after support.
	player.position=Vector3(-12,.68,0);player.reset_motion();await frames(3)
	var buffered:=false;before_count=player.jump_count
	for tick in 65:
		await frames(1)
		if not buffered and player.position.y<.25 and not player.is_on_floor():
			key(KEY_SPACE,true);key(KEY_SPACE,false);buffered=true
	check("pre-landing input buffer starts exactly one supported jump",buffered and player.jump_count==before_count+1 and player.is_on_floor(),{"buffered":buffered,"jumps":player.jump_count-before_count})
	var passed:=checks.all(func(row):return row.passed)
	DirAccess.make_dir_recursive_absolute("res://build")
	FileAccess.open("res://build/jump-motion.json",FileAccess.WRITE).store_string(JSON.stringify({"passed":passed,"checks":checks,"samples":samples,"engine":Engine.get_version_info().string,"source_commit":OS.get_environment("OROM_SOURCE_COMMIT"),"scope":"Actual native input/collision and imported evaluated joints; separate rendered inspection remains required."},"\t"))
	world.queue_free();controls.queue_free();await frames(3)
	print("OROM_JUMP_MOTION_"+("OK" if passed else "FAILED")+" checks="+str(checks.size()))
	quit(0 if passed else 1)
