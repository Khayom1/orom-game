extends SceneTree
## Actual full game, real household routes and imported skinned residents.
## The observer/camera and clock are arranged; NPC positions/arrival are not.
const Scene=preload("res://game/main.tscn")
var game: Node3D
var camera: Camera3D
var checks: Array[Dictionary]=[]
var report: Dictionary={}

func _initialize() -> void: run.call_deferred()

func check(title: String, passed: bool, detail: Variant="") -> void:
	checks.append({"test":title,"passed":passed,"detail":detail})
	print(("PASS " if passed else "FAIL ")+title+" "+str(detail))

func frames(count: int) -> void:
	for i in count: await physics_frame

func arrive(activity: String, budget: int) -> bool:
	for i in budget:
		await physics_frame
		var complete: bool=game.village.nav_ready
		for actor in game.village.humans:
			complete=complete and actor.daily_activity==activity and actor.arrived and actor.seated
		if complete: return true
	return false

func settled(actors: Array, budget: int) -> bool:
	var stable_ticks:=0
	for tick in budget:
		await physics_frame
		var complete:=true
		for actor in actors:
			complete=complete and actor.arrived and actor.seated and actor.avatar.active_clip=="sit_chair_idle" and actor.avatar.action_name!="sit_transition"
		stable_ticks=stable_ticks+1 if complete else 0
		# The authored idle must remain active beyond its .32s blend. Arrival
		# alone is not evidence that the visible sit-down animation has ended.
		if stable_ticks>=24:return true
	return false

func capture(title: String, at: Vector3, target: Vector3, fov: float) -> void:
	camera.global_position=at
	camera.fov=fov
	camera.look_at(target,Vector3.UP)
	# Precipitation/indoor acoustics follow the physical observer in production.
	# Keep that observer at this inspection viewpoint, not outside the house.
	game.player.global_position=Vector3(at.x,game._walk_height(at.x,at.z)+.05,at.z)
	game._update_climate(0.0)
	check("indoor observer excludes rain "+title,game.player.indoors and not game.atmosphere.rain.visible,game.player.global_position)
	RenderingServer.render_loop_enabled=true
	for i in 5: await process_frame
	await RenderingServer.frame_post_draw
	var image:=root.get_texture().get_image()
	var error:=image.save_png("res://build/village-"+title+".png")
	check("actual render saved "+title,error==OK,{"width":image.get_width(),"height":image.get_height()})
	RenderingServer.render_loop_enabled=false

func _set_time(hour: float) -> void:
	game.climate.elapsed_seconds=(hour-game.Climate.START_HOUR)*60.0
	game._update_climate(0.0)

func bones(actor: Node3D) -> Dictionary:
	var rig: Skeleton3D=actor.avatar.skeleton
	var result: Dictionary={"actor":actor.actor_id,"feet_origin":actor.global_position,"seat":actor.seat_position,"clip":actor.avatar.active_clip,"arrived":actor.arrived,"seated":actor.seated}
	for suffix in ["Pelvis","L Foot","R Foot","Head"]:
		var index:=rig.find_bone("Bip01 "+suffix)
		if index>=0: result[suffix]=rig.to_global(rig.get_bone_global_pose(index).origin)
	return result

func supported_pose(actor: Node3D) -> bool:
	var pose:=bones(actor)
	var hips: Vector3=Basis(Vector3.UP,actor.seat_facing).inverse()*(pose.Pelvis-actor.global_position)
	var feet_floor:=true
	for name in ["L Foot","R Foot"]:
		var height: float=pose[name].y-game._walk_height(pose[name].x,pose[name].z)
		feet_floor=feet_floor and height>=.015 and height<=.18
	return actor.global_position.distance_to(actor.seat_position)<.06 and absf(hips.x)<.25 and hips.z>.32 and hips.z<.65 and hips.y>.46 and hips.y<.74 and feet_floor

func pelvis_over_bed(actor: Node3D) -> bool:
	for home in game.settlement.homes:
		for bed in home.beds:
			if str(bed.id)!=actor.assigned_bed:continue
			var point: Vector3=bed.pose.affine_inverse()*bones(actor).Pelvis
			# Actual mattress footprint is 1.56 x 2.08m. The pelvis centre must
			# reach its front edge; a correct capsule marker alone cannot prove it.
			report[actor.actor_id+"_bed_pelvis_local"]=point
			return absf(point.x)<.80 and point.z>=-1.07 and point.z<1.07 and absf(point.y)<.18
	return false

func run() -> void:
	if DisplayServer.get_name()=="headless": push_error("Actual village capture needs a renderer");quit(2);return
	RenderingServer.render_loop_enabled=false
	game=Scene.instantiate()
	game.inspection=true
	root.add_child(game)
	game.set_process(false)
	game.life.save_enabled=false
	game.village.save_enabled=false
	game.controls.hud_visible=false
	game.player.enabled=false
	game.player.visible=false
	# Inspection observer only. Residents begin at their shipped yard positions
	# and must reach every photographed chair/bed through ordinary movement.
	game.player.global_position=Vector3(-22,6.55,125)
	game.settlement.set_observer(game.player.global_position)
	Engine.max_fps=0
	camera=Camera3D.new()
	camera.near=0.035
	camera.far=340.0
	game.add_child(camera)
	camera.make_current()
	_set_time(12.7)
	var sheltered:=await arrive("shelter",2100)
	check("skinned residents actually walk indoors before sofa capture",sheltered,game.village.diagnostics())
	var first=game.village.humans[0]
	var second=game.village.humans[1]
	var sofa_settled:=await settled([first,second],720)
	var mid: Vector3=(first.global_position+second.global_position)*0.5
	var front:=Basis(Vector3.UP,first.seat_facing)
	report["sofa"]=[bones(first),bones(second)]
	check("family seated conversation retains supported authored sitting",sofa_settled and supported_pose(first) and supported_pose(second),[first.avatar.active_clip,second.avatar.active_clip])
	await capture("family-sofa",mid+front*Vector3(0,1.48,-3.0),mid+Vector3.UP*0.78,65.0)
	await capture("sofa-contact",mid+front*Vector3(1.6,1.00,-2.30),mid+Vector3.UP*0.55,59.0)
	_set_time(22.7)
	var night:=await arrive("night_rest",2100)
	check("skinned night-rest capture follows real assigned-bed arrival",night,game.village.diagnostics())
	var bed_settled:=await settled([first,second],720)
	report["bed_rest"]=[bones(first),bones(second)]
	check("bed rest uses the real sitting clip and assigned bed",bed_settled and supported_pose(first) and supported_pose(second) and first.reservation_id==first.assigned_bed and second.reservation_id==second.assigned_bed)
	check("both actual pelvis centres reach the mattress support",pelvis_over_bed(first) and pelvis_over_bed(second))
	await capture("bed-rest",first.global_position+front*Vector3(-1.7,1.50,-0.65),first.global_position+Vector3.UP*0.72+front*Vector3(0,0,0.22),65.0)
	RenderingServer.render_loop_enabled=true
	var passed:=true
	for item in checks: passed=passed and bool(item.passed)
	report.merge({"passed":passed,"checks":checks,"source":Engine.get_version_info().string,"renderer":RenderingServer.get_current_rendering_method(),"physical_A35":false,"npc_positions_arranged":false,"observer_and_clock_arranged":true,"lying_sleep":false},true)
	var file:=FileAccess.open("res://build/village-life-render.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"));file.close()
	game.queue_free()
	await frames(5)
	print("OROM_VILLAGE_LIFE_RENDER_OK" if passed else "OROM_VILLAGE_LIFE_RENDER_FAILED")
	quit(0 if passed else 1)
