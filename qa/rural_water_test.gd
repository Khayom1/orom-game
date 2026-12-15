extends SceneTree
## Reconstructed after executor loss. Actual terrain triangles, bridge shapes,
## native input and imported skinned hand contact; no animation event injection.
const Rural=preload("res://game/rural_layout.gd")
const Bridge=preload("res://game/rural_bridge.gd")
const Player=preload("res://game/player.gd")
const Controls=preload("res://game/touch_controls.gd")
const Visual=preload("res://game/character_visual.gd")
const Interaction=preload("res://game/interaction.gd")
const CREEK:=Vector3(420,84.5,1472.5)
var world:Node3D
var player:CharacterBody3D
var controls:Control
var interaction:Node
var checks:Array[Dictionary]=[]
var steps:Array[Dictionary]=[]
var contacts:Array[Dictionary]=[]

func _initialize() -> void:_run.call_deferred()
func frames(count:int) -> void:
	for i in count:await physics_frame
func check(label:String,ok:bool,detail:Variant="") -> void:
	checks.append({"test":label,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))
func key(code:Key,pressed:bool) -> void:
	var event:=InputEventKey.new();event.physical_keycode=code;event.pressed=pressed
	Input.parse_input_event(event);Input.flush_buffered_events()
func box(at:Vector3,size:Vector3) -> StaticBody3D:
	var body:=StaticBody3D.new();body.position=at;body.collision_layer=1
	var shape:=BoxShape3D.new();shape.size=size
	var collision:=CollisionShape3D.new();collision.shape=shape;body.add_child(collision);world.add_child(body)
	return body
func terrain(at:Vector3,half:float,step:float) -> void:
	var triangles:=PackedVector3Array()
	var count:=int(round(half*2.0/step))
	for x in count:
		for z in count:
			var left:=at.x-half+x*step;var back:=at.z-half+z*step
			var a:=Vector3(left,Rural.height(left,back),back)
			var b:=Vector3(left+step,Rural.height(left+step,back),back)
			var c:=Vector3(left,Rural.height(left,back+step),back+step)
			var d:=Vector3(left+step,Rural.height(left+step,back+step),back+step)
			# Same clockwise top-face winding as the production terrain mesh.
			triangles.append_array(PackedVector3Array([a,b,d,a,d,c]))
	var body:=StaticBody3D.new();body.collision_layer=1
	var shape:=ConcavePolygonShape3D.new();shape.set_faces(triangles)
	var collision:=CollisionShape3D.new();collision.shape=shape;body.add_child(collision);world.add_child(body)
func place(at:Vector3,first:=true,pitch:float=-1.18,yaw:float=0.0) -> void:
	controls.reset_input();player.global_position=at;player.velocity=Vector3.ZERO
	player.yaw=yaw;player.pitch=pitch;player.first_person=first;player.sitting=false
	player.distance_since_step=0;player.jump_buffer=0;player.coyote_time=0
func settle() -> void:await frames(70)
func touch_water() -> void:
	key(KEY_E,true);key(KEY_E,false);await frames(80)
func water_contact(kind:StringName,_object:Node3D) -> void:
	if kind!=&"water":return
	var at:Vector3=interaction.last_water_point
	var hand:Transform3D=player.avatar.get_hand_transform()
	contacts.append({"at":at,"hand":hand.origin,"gap":hand.origin.distance_to(at),"progress":player.avatar.action_progress,"first_person":player.first_person})

func _run() -> void:
	root.size=Vector2i(1280,720)
	world=Node3D.new();root.add_child(world)
	terrain(CREEK,10.0,.5)
	terrain(Rural.BRIDGE_CENTER,24.0,1.0)
	var bridge:=Bridge.new();world.add_child(bridge)
	box(Vector3(0,-3.5,-8),Vector3(24,1,18))
	controls=Controls.new();root.add_child(controls)
	player=Player.new();player.controls=controls;player.terrain_height=Rural.walk_height
	player.water_bed_height=Rural.height
	player.water_height=Rural.water_height;player.position=CREEK+Vector3.UP*.2;world.add_child(player)
	player.stepped.connect(func(at:Vector3,surface:StringName,power:float):steps.append({"at":at,"surface":surface,"power":power}))
	var level:=Rural.water_height(CREEK.x,CREEK.z)
	var bed:=Rural.height(CREEK.x,CREEK.z)
	check("published elevated stream has a finite shallow physical bed",absf(level-84.5)<.001 and level-bed>.35 and level-bed<.48,{"water":level,"bed":bed})
	check("dry inland banks have no water plane",not is_finite(Rural.water_height(CREEK.x+6,CREEK.z)))
	check("original lake keeps sea-level water",Rural.water_height(0,-8)==0)
	player.water_height=Callable()
	check("unset provider preserves standalone lake fixtures",player.water_surface_at(0,-8)==0)
	player.water_height=func(_x:float,_z:float)->float:return NAN
	var invalid_nan:=not is_finite(player.water_surface_at(0,0))
	player.water_height=func(_x:float,_z:float)->String:return "dry"
	check("nonfinite or nonnumeric provider values cannot enter physics",invalid_nan and not is_finite(player.water_surface_at(0,0)))
	player.water_height=Rural.water_height
	place(Vector3(CREEK.x,bed+.08,CREEK.z),true,-1.18,atan2(10.0,115.0));await settle()
	check("real capsule wades on elevated stream ground",player.is_on_floor() and player.in_water and not player.swimming and absf(player.global_position.y-bed)<.06,{"position":player.global_position,"water_level":player.water_level})
	key(KEY_W,true);await frames(45)
	check("actual keyboard walking is slowed by elevated shallow water",player.in_water and player.locomotion_speed>1.2 and player.locomotion_speed<1.6,player.locomotion_speed)
	key(KEY_SHIFT,true);await frames(40)
	check("running input cannot turn stream wading into land sprint",player.in_water and controls.running() and player.locomotion_speed<1.6,player.locomotion_speed)
	check("actual movement emits wet footsteps at stream altitude",steps.any(func(row):return row.surface==&"water" and row.at.y>80),steps)
	controls.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT);await frames(24)
	check("focus loss clears real water movement input",controls.movement()==Vector2.ZERO and player.velocity.length()<.04)
	var center:Vector3=Rural.BRIDGE_CENTER
	place(center+Vector3.UP*.08);await settle()
	check("physical deck stays dry above a finite stream provider",player.is_on_floor() and not player.in_water and not player.swimming and is_finite(player.water_level) and player.position.y>player.water_level+2.5,{"position":player.position,"water":player.water_level})
	var deck_start:=player.position
	key(KEY_W,true);await frames(28);key(KEY_W,false);await frames(8)
	check("actual walking remains supported by the sloped dry bridge",player.is_on_floor() and not player.in_water and player.position.distance_to(deck_start)>.65,player.position)
	place(Vector3(center.x,Rural.height(center.x,center.z)+.08,center.z));await settle()
	check("under-bridge feet override the deck-valued walk provider",player.is_on_floor() and player.in_water and not player.swimming and Rural.walk_height(player.position.x,player.position.z)>player.position.y+2.5,{"feet":player.position,"provider":Rural.walk_height(player.position.x,player.position.z)})
	player.water_height=func(_x:float,_z:float)->float:return -INF
	await frames(3)
	check("removing local water clears wading without moving the body",not player.in_water and not player.swimming and player.is_on_floor())
	player.water_height=Rural.water_height
	player.terrain_height=func(_x:float,_z:float)->float:return -3.0
	player.water_bed_height=func(_x:float,_z:float)->float:return -3.0
	place(Vector3(0,-.72,-8),true,0);await frames(90)
	key(KEY_W,true);await frames(50);key(KEY_W,false)
	check("deep lake uses surface-relative physical draft and retains swimming speed",player.swimming and player.in_water and absf(player.position.y-player.swim_motion.float_target())<.06 and player.locomotion_speed>1.65 and player.locomotion_speed<1.95,{"feet":player.position,"target_y":player.swim_motion.float_target(),"speed":player.locomotion_speed})
	player.terrain_height=Rural.walk_height
	player.water_bed_height=Rural.height
	var dry:=Vector3(CREEK.x+5,Rural.height(CREEK.x+5,CREEK.z)+.08,CREEK.z)
	place(dry);await settle()
	check("return to real dry inland ground has no phantom swimming",player.is_on_floor() and not player.in_water and not player.swimming and not is_finite(player.water_level))
	var avatar:=Visual.new();avatar.model_index=0;player.add_child(avatar);player.avatar=avatar
	interaction=Interaction.new();world.add_child(interaction);interaction.setup(player,controls)
	interaction.performed.connect(water_contact)
	controls.action_requested.connect(func(action:StringName):interaction.execute(action))
	place(Vector3(CREEK.x,bed+.08,CREEK.z));await settle()
	check("contact fixture uses the actual imported player skin",avatar.ready_for_animation and avatar.skeleton!=null and avatar.arms_skeleton!=null)
	interaction.refresh_context()
	check("first-person gaze proposes local water but performs nothing",interaction.action==&"water" and contacts.is_empty(),interaction.last_water_point)
	await touch_water()
	var first:Dictionary=contacts.back() if not contacts.is_empty() else {}
	check("explicit input commits one skinned hand contact at actual stream height",contacts.size()==1 and absf(float(first.get("at",Vector3.ZERO).y)-level)<.08 and float(first.get("gap",99))<.15 and float(first.get("progress",0))>=.58 and float(first.get("progress",1))<.63,first)
	await frames(90)
	check("continued gaze cannot repeat the water action",contacts.size()==1 and not interaction.busy)
	place(Vector3(CREEK.x,bed+.08,CREEK.z),false);await settle();interaction.refresh_context()
	check("third-person camera proposes the same real local surface",interaction.action==&"water" and absf(interaction.last_water_point.y-level)<.1,interaction.last_water_point)
	var previous:=contacts.size();await touch_water()
	var third:Dictionary=contacts.back() if not contacts.is_empty() else {}
	check("third-person explicit input keeps actual hand alignment",contacts.size()==previous+1 and not bool(third.get("first_person",true)) and float(third.get("gap",99))<.15,third)
	place(Vector3(center.x,Rural.height(center.x,center.z)+.08,center.z),true);await settle();interaction.refresh_context()
	check("reachable stream below a real bridge remains selectable",interaction.action==&"water" and interaction.last_water_point.y<center.y-2.0,interaction.last_water_point)
	previous=contacts.size();await touch_water()
	check("under-bridge hand contact uses water height rather than deck height",contacts.size()==previous+1 and absf(interaction.last_water_point.y-Rural.water_height(interaction.last_water_point.x,interaction.last_water_point.z))<.045 and float(contacts.back().get("gap",99))<.15)
	place(center+Vector3.UP*.08,true);await settle();interaction.refresh_context()
	check("dry bridge deck does not expose a water-through-floor action",interaction.action!=&"water" and not interaction.execute(&"water"))
	place(Vector3(CREEK.x,bed+.08,CREEK.z),true);await settle();interaction.refresh_context()
	var contact:Vector3=interaction.last_water_point
	var had_context:bool=interaction.action==&"water"
	var cover:=box(contact+Vector3.UP*.12,Vector3(.24,.10,.24));await frames(5);interaction.refresh_context()
	check("real intervening collider hides water context",had_context and interaction.action!=&"water" and not interaction.execute(&"water"))
	cover.queue_free();await frames(5);interaction.refresh_context()
	previous=contacts.size();key(KEY_E,true);key(KEY_E,false);await frames(8)
	var started:bool=interaction.busy and interaction.pending_action==&"touch"
	cover=box(interaction.pending_water+Vector3.UP*.12,Vector3(.24,.10,.24));await frames(80)
	check("obstruction arriving before authored contact cancels water action",started and contacts.size()==previous and not interaction.busy)
	cover.queue_free();await frames(5);interaction.refresh_context()
	key(KEY_E,true);key(KEY_E,false);await frames(8)
	started=interaction.busy and interaction.pending_action==&"touch"
	player.water_height=func(_x:float,_z:float)->float:return -INF
	await frames(80)
	check("water disappearing before contact cannot emit a false splash",started and contacts.size()==previous and not interaction.busy)
	var passed:=checks.all(func(row):return row.passed)
	DirAccess.make_dir_recursive_absolute("res://build")
	FileAccess.open("res://build/rural-water.json",FileAccess.WRITE).store_string(JSON.stringify({"passed":passed,"checks":checks,"engine":Engine.get_version_info().string,"contacts":contacts,"physical_A35":false,"reconstructed_after_executor_loss":true,"scope":"Native physics and input, actual imported skinned contact; no rendered-image or hardware-performance claim"},"\t"))
	world.queue_free();controls.queue_free();await frames(4)
	print("OROM_RURAL_WATER_"+("OK" if passed else "FAIL")+" checks="+str(checks.size()))
	quit(0 if passed else 1)
