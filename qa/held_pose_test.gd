extends SceneTree
## LR-002: native input drives the real Player, finite pickups and imported skin.
## Numeric contacts complement the separately inspected full-scene renders.
const Scene=preload("res://game/main.tscn")
const HandSkin=preload("res://qa/hand_skin.gd")
var game:Node3D
var phone:Node3D
var checks:Array[Dictionary]=[]
var samples:Array[Dictionary]=[]
var stone:RigidBody3D
var pickup_target:=Vector3.ZERO
var stone_contacts:Array[Dictionary]=[]
func _initialize()->void:run.call_deferred()
func ticks(count:int)->void:
	for i in count:await physics_frame;await process_frame
func key(code:Key,pressed:bool)->void:
	var event:=InputEventKey.new();event.physical_keycode=code;event.pressed=pressed
	Input.parse_input_event(event);Input.flush_buffered_events()
func press(code:Key)->void:key(code,true);key(code,false)
func check(label:String,ok:bool,detail:Variant="")->void:
	checks.append({"test":label,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))
func phone_sample(stage:String)->Dictionary:
	var avatar:Node3D=game.player.avatar
	var rig:Skeleton3D=avatar.skeleton
	var wrist:Vector3=rig.global_transform*rig.get_bone_global_pose(rig.find_bone("Bip01 R Hand")).origin
	var result:={"stage":stage,"visible":phone.model.visible,"gap":wrist.distance_to(phone.hand_target()),"contact":avatar.phone_contact_ready(phone.hand_target(),phone.model.global_transform),"hold":phone.hold_weight,"grip":phone.grip_weight,"pose":avatar._phone_weight}
	samples.append(result);return result
func track_phone(stage:String,count:int)->Dictionary:
	var result:={"visible_samples":0,"bad_contacts":0,"max_gap":0.0}
	for i in count:
		await ticks(1)
		var sample:=phone_sample(stage)
		if sample.visible:
			result.visible_samples+=1;result.max_gap=maxf(result.max_gap,sample.gap)
			if not sample.contact:result.bad_contacts+=1
	return result
func aim_stone()->void:
	game.player.first_person=true
	game.player.pitch=-1.10
	await ticks(45)
	var direction:Vector3=stone.position-game.player.camera.global_position
	game.player.yaw=atan2(-direction.x,-direction.z)
	game.player.pitch=clampf(asin(direction.normalized().y),-1.18,.68)
	await ticks(20);game.interaction.refresh_context()

func stone_contact(action:String,phase:String)->void:
	if phase!="contact" or action not in ["pickup","place","throw"]:return
	var at:Vector3=game.player.avatar.get_hand_transform().origin
	stone_contacts.append({"action":action,"grip":at,"stone":stone.global_position,"pickup_gap":at.distance_to(pickup_target),"support_gap":stone.position.y-game._walk_height(stone.position.x,stone.position.z),"speed":stone.linear_velocity.length()})

func stone_trials()->void:
	game.player.position=Vector3(4,game._walk_height(4,7)+.04,7);game.player.reset_motion()
	stone=game.stones.get_child(12);stone.freeze=true;stone.linear_velocity=Vector3.ZERO;stone.angular_velocity=Vector3.ZERO
	stone.position=Vector3(4.12,game._walk_height(4.12,6.3)+.065,6.3)
	await aim_stone()
	check("finite original stone remains selected by actual gaze and reach",game.interaction.target==stone and game.interaction.action==&"pickup")
	game.player.avatar.action_event.connect(stone_contact)
	pickup_target=stone.position
	press(KEY_P);await ticks(38);press(KEY_E)
	check("explicit pickup first pockets the occupied hand without attaching the stone",not phone.is_open and game.products._pending_hand_kind==&"pickup" and game.interaction.held==null and not stone.held)
	var pocket:Dictionary=await track_phone("pickup_pocket",34)
	await ticks(60)
	check("queued pickup revalidates and acquires only that same stone",game.interaction.held==stone and stone.held and phone.grip_weight==0 and pocket.bad_contacts==0)
	var pickups:=stone_contacts.filter(func(row):return row.action=="pickup")
	check("pickup contacts the selected center before attachment without a distant pop",pickups.size()==1 and pickups[0].pickup_gap<.035,pickups)
	var rig:Skeleton3D=game.player.avatar.skeleton
	var palm:Dictionary=HandSkin.palm_surface(game.player.avatar,"R",HandSkin.points(game.player.avatar,"R"))
	var finger_gaps:Array[float]=[]
	for digit in range(1,5):
		var pose:Transform3D=rig.global_transform*rig.get_bone_global_pose(rig.find_bone("Bip01 R Finger%d2"%digit))
		finger_gaps.append((pose.origin+pose.basis.x*.012).distance_to(stone.position))
	check("actual palm supports the stone and curled fingertips surround it",palm.sampled_vertices>10 and (palm.normal as Vector3).dot(Vector3.UP)>.95 and stone.global_basis.y.dot(Vector3.UP)>.95 and finger_gaps.filter(func(gap):return gap<.12).size()>=3,{"measured_skin_palm":palm,"finger_gaps":finger_gaps})
	game.player.first_person=false;key(KEY_D,true)
	var max_gap:=0.0
	for i in 35:
		await ticks(1);max_gap=maxf(max_gap,stone.position.distance_to(game.interaction.hand_transform().origin))
	key(KEY_D,false);await ticks(30)
	check("moving with the real finite stone preserves its palm attachment",max_gap<.003 and game.interaction.held==stone,max_gap)
	press(KEY_Q);await ticks(70)
	var places:=stone_contacts.filter(func(row):return row.action=="place")
	check("place releases at the real supported surface with gravity restored",places.size()==1 and places[0].support_gap>.04 and places[0].support_gap<.13 and game.interaction.held==null and not stone.freeze and not stone.held,places)
	await aim_stone();pickup_target=stone.position;press(KEY_E);await ticks(65)
	check("placed stone can be retrieved again through the ordinary input path",game.interaction.held==stone)
	game.player.pitch=.03;await ticks(15);press(KEY_E);await ticks(55)
	var throws:=stone_contacts.filter(func(row):return row.action=="throw")
	check("explicit throw releases once with real finite-body launch momentum",throws.size()==1 and throws[0].speed>10 and game.interaction.held==null and not stone.held,throws)
	check("handling keeps the original finite stone population",game.stones.get_child_count()==16)

func run()->void:
	Engine.max_fps=0;root.size=Vector2i(1280,720)
	game=Scene.instantiate();game.inspection=true;root.add_child(game);phone=game.products.phone
	game.player.position=Vector3(4,game._walk_height(4,7)+.04,7)
	game.player.yaw=0;game.player.pitch=-.13;game.player.first_person=false
	await ticks(40)
	press(KEY_P)
	var opening:Dictionary=await track_phone("opening",40)
	check("drawing a visible handset follows the actual palm from a reachable pocket",opening.visible_samples>8 and opening.bad_contacts==0 and phone.hold_weight>.999,opening)
	for entry in [["forward",KEY_W],["back",KEY_S],["left",KEY_A],["right",KEY_D]]:
		var start:Vector3=game.player.position
		key(entry[1],true)
		var tracked:Dictionary=await track_phone(entry[0],45)
		key(entry[1],false);await ticks(20)
		check("native "+entry[0]+" movement keeps wrist and every digit behind the glass",game.player.position.distance_to(start)>.7 and tracked.bad_contacts==0 and tracked.max_gap<.025,tracked)
	press(KEY_C);await ticks(35)
	var avatar:Node3D=game.player.avatar
	var rig:Skeleton3D=avatar.skeleton
	var arms:Skeleton3D=avatar.arms_skeleton
	var wrist:Vector3=rig.global_transform*rig.get_bone_global_pose(rig.find_bone("Bip01 R Hand")).origin
	var first_wrist:Vector3=arms.global_transform*arms.get_bone_global_pose(arms.find_bone("Bip01 R Hand")).origin
	check("ordinary First Person uses the same evaluated grip",game.player.first_person and wrist.distance_to(first_wrist)<.001 and avatar.phone_contact_ready(phone.hand_target(),phone.model.global_transform))
	press(KEY_C);await ticks(35)
	check("Phone Focus still waits for real case and fingertip contact",phone.focus_mode and not game.player.enabled and avatar.phone_contact_ready(phone.hand_target(),phone.model.global_transform))
	var before:Transform3D=phone.model.global_transform
	phone.selfie=true;await ticks(3)
	check("rear-to-selfie switching leaves the held handset physically stable",before.origin.distance_to(phone.model.global_position)<.003 and avatar.phone_contact_ready(phone.hand_target(),phone.model.global_transform))
	press(KEY_P)
	var closing:Dictionary=await track_phone("pocketing",40)
	check("pocketing retains contact until the handset is concealed",closing.visible_samples>8 and closing.bad_contacts==0,closing)
	check("completed pocketing releases camera, pose and movement",not phone.is_open and not phone.focus_mode and not phone.model.visible and phone.grip_weight==0.0 and avatar._phone_weight==0.0 and game.player.enabled)
	press(KEY_P);await ticks(5);press(KEY_P);await ticks(35)
	check("an interrupted draw reverses without leaving a visible detached prop",not phone.model.visible and phone.grip_weight==0.0 and avatar._phone_weight==0.0)
	await stone_trials()
	var ok:=checks.all(func(row):return row.passed)
	FileAccess.open("res://build/held-pose.json",FileAccess.WRITE).store_string(JSON.stringify({"passed":ok,"checks":checks,"samples":samples,"stone_contacts":stone_contacts,"engine":Engine.get_version_info().string,"scope":"Actual full scene and native input; numerical physical contacts, with separate grip_capture visual inspection. No hardware FPS claim."},"\t"))
	game.soundscape.shutdown();phone.music.stop();phone.music.stream=null
	while not game.soundscape.playbacks_retired():await process_frame
	game.queue_free();await ticks(5)
	print("OROM_HELD_POSE_OK" if ok else "OROM_HELD_POSE_FAILED");quit(0 if ok else 1)
