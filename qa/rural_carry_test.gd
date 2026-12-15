extends SceneTree
const Resident=preload("res://game/rural_resident.gd")
const Carry=preload("res://game/rural_carry_visual.gd")
var checks: Array[Dictionary]=[]
func _initialize() -> void:_run.call_deferred()
func check(label: String, ok: bool, detail: Variant="") -> void:
	checks.append({"test":label,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))
func _run() -> void:
	var world:=Node3D.new();root.add_child(world)
	var actor:=Resident.new();actor.actor_id="bog_aziz";actor.model_index=6;world.add_child(actor)
	actor.set_physics_process(false)
	var observer:=Node3D.new();world.add_child(observer)
	var prop: Node3D=actor.get_node("CarriedFlourSack")
	prop.automatic=false;prop.set_physics_process(false);prop.observer=observer
	for i in 3:await physics_frame
	prop.tick(1.0/60)
	check("empty supply state shows no invented carried bag",not prop.visible and prop.amount==0 and actor.food_carried==0)
	actor.food_carried=4
	for i in 180:
		prop.tick(1.0/60)
		actor.avatar.update_motion(1.0/60,Vector3(0,0,-1.1),false,false,true,0,false)
		await physics_frame
	check("actual carried supplies reveal the original shared sack mesh",prop.visible and prop.sack.mesh==Carry.mesh_resource() and prop.mark.text=="ОРД" and actor.food_carried==4)
	var hands: Array[Vector3]=prop.hand_targets();var gaps: Array[float]=[]
	for i in 2:
		var key: String="Bip01_"+("R" if i==0 else "L")+"_Hand"
		var bone: int=actor.avatar.skeleton.find_bone(key)
		if bone<0:
			for b in actor.avatar.skeleton.get_bone_count():
				var name: String=actor.avatar.skeleton.get_bone_name(b)
				if name.ends_with(("R" if i==0 else "L")+" Hand"):bone=b;break
		var at: Vector3=actor.avatar.skeleton.global_transform*actor.avatar.skeleton.get_bone_global_pose(bone).origin if bone>=0 else Vector3(INF,INF,INF)
		gaps.append(at.distance_to(hands[i]))
	check("both actual skinned wrists reach the supported sack grip",gaps[0]<.09 and gaps[1]<.09,gaps)
	actor.facing=PI*.55;actor.position=Vector3(3,0,-4)
	prop.tick(.25)
	check("sack follows real facing and position without altering route or inventory",prop.global_position.distance_to(actor.position+Basis(Vector3.UP,actor.facing)*Vector3(0,1.19,-.30))<.02 and actor.food_carried==4 and actor.route.is_empty())
	actor.seated=true;prop.tick(.5)
	check("seated owner hides package and releases only its own hand pose",not prop.visible and actor.avatar._drive_desired==0)
	actor.seated=false;prop.tick(.5);observer.position=Vector3(100,0,0);prop.tick(.5)
	check("distant carried state preserves inventory while culling draw and IK work",not prop.visible and actor.food_carried==4)
	observer.position=actor.position;actor.food_carried=0;prop.tick(.5)
	check("delivery clears prop without generating or deleting inventory itself",not prop.visible and actor.food_carried==0)
	var passed:=checks.all(func(item):return item.passed)
	var file:=FileAccess.open("res://build/rural-carry.json",FileAccess.WRITE);file.store_string(JSON.stringify({"passed":passed,"checks":checks},"\t"));file.close()
	world.queue_free();for i in 12:await physics_frame
	print("OROM_RURAL_CARRY_"+("OK" if passed else "FAIL")+" checks="+str(checks.size()))
	quit(0 if passed else 1)
