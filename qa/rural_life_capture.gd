extends SceneTree
## Actual assembled main scene. Only observer, camera and clock are staged;
## residents walk from their shipped homes and the finite truck is untouched.
const Scene=preload("res://game/main.tscn")
var game: Node3D
var camera: Camera3D
var checks: Array[Dictionary]=[]
var views: Array[Dictionary]=[]
var started_msec:=0

func _initialize() -> void:_run.call_deferred()
func check(label: String,ok: bool,detail: Variant="") -> void:
	checks.append({"test":label,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))
func frames(count: int) -> void:
	for i in count:await physics_frame

func shot(title: String,eye: Vector3,target: Vector3) -> void:
	# Freeze an actually reached pose during the photograph, preserving every
	# transform, inventory entry and authored skin. This is an inspection cut.
	var mode: int=game.process_mode
	game.process_mode=Node.PROCESS_MODE_DISABLED
	camera.position=eye;camera.look_at(target);camera.fov=54;camera.make_current()
	RenderingServer.render_loop_enabled=true
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	var photo:=root.get_texture().get_image()
	var saved:=photo!=null and not photo.is_empty() and photo.save_png("res://build/rural-life-"+title+".png")==OK
	check("real skinned scene captured "+title,saved)
	views.append({"view":title,"eye":eye,"target":target,"stock":game.rural_life.services.bogiston.stock,"delivery":game.rural_life.delivery.diagnostics()})
	RenderingServer.render_loop_enabled=false
	game.process_mode=mode

func hand_gaps(actor: Node3D,prop: Node3D) -> Array:
	var result: Array=[]
	var targets: Array=prop.hand_targets()
	for side in ["R","L"]:
		var index: int=actor.avatar.skeleton.find_bone("Bip01 "+side+" Hand")
		if index<0:index=actor.avatar.skeleton.find_bone("Bip01_"+side+"_Hand")
		var at: Vector3=actor.avatar.skeleton.to_global(actor.avatar.skeleton.get_bone_global_pose(index).origin) if index>=0 else Vector3.INF
		result.append(at.distance_to(targets[result.size()]))
	return result

func _run() -> void:
	if DisplayServer.get_name()=="headless":push_error("Rural life capture needs an actual renderer");quit(2);return
	started_msec=Time.get_ticks_msec()
	root.size=Vector2i(1280,720);RenderingServer.render_loop_enabled=false
	game=Scene.instantiate();game.inspection=true;root.add_child(game)
	game.set_process(false);game.frame_sampling_active=false
	game.controls.hud_visible=false;game.player.enabled=false;game.player.set_physics_process(false);game.player.avatar.visible=false
	game.player.position=Vector3(-250,34.05,800)
	game.settings.adaptive=false;game.settings.quality=1;game._apply_settings();Engine.max_fps=0
	game.climate.elapsed_seconds=(9.7-game.Climate.START_HOUR)*60.0;game._update_climate(0.0)
	game._update_rural_observers()
	camera=Camera3D.new();camera.near=.03;camera.far=400;game.add_child(camera);camera.make_current()
	var ready:=false
	var deadline:=Time.get_ticks_msec()+45000
	while Time.get_ticks_msec()<deadline:
		game._update_rural_observers()
		if game.rural_life.near_sites.has("bogiston") and game.rural_life.near_sites.bogiston.nav_ready and game.world_stream.is_area_ready(Vector3(-250,34,800),55):ready=true;break
		await process_frame
	check("actual district geometry and household navigation become ready",ready)
	if not ready:await finish();return
	var owner: CharacterBody3D=game.rural_life.resident_by_id("bog_aziz")
	var owner_start: Vector3=owner.position
	var work_shot:=false
	var carry_shot:=false
	var done:=false
	for frame in 18000:
		await physics_frame
		if frame%20==0:game._update_rural_observers()
		if not work_shot and game.rural_life.service_status("bogiston").open:
			var site: Node3D=game.rural_world.sites.bogiston
			var bakery: Node3D=site.buildings[3]
			await shot("staffed-bakery",bakery.to_global(Vector3(-1.9,1.65,-1.4)),bakery.to_global(Vector3(-3.2,1.0,3.5)))
			work_shot=true
		var prop: Node3D=owner.get_node_or_null("CarriedFlourSack")
		if not carry_shot and game.rural_life.delivery.phase=="handoff" and owner.food_carried==4 and prop!=null and prop.visible and prop.amount>.99:
			game.player.position=owner.position+Basis(Vector3.UP,owner.facing)*Vector3(-1.6,0,-2.4)
			# Let near animation/IK catch up to the actual carry state, then
			# require both real skin wrists at the sack's supported grip.
			await frames(45)
			var gaps:=hand_gaps(owner,prop)
			check("actual four carried portions drive both supported skinned hands",owner.food_carried==4 and prop.visible and gaps[0]<.10 and gaps[1]<.10,{"gaps_m":gaps,"owner_moved_m":owner.position.distance_to(owner_start),"cargo":game.rural_life._trip_vehicle().cargo_manifest().size()})
			var axis:=Basis(Vector3.UP,owner.facing)
			await shot("carried-flour",owner.position+axis*Vector3(-1.65,1.48,-2.65),owner.position+Vector3.UP*.98)
			await shot("carry-contact",owner.position+axis*Vector3(.65,1.32,-1.35),owner.position+axis*Vector3(0,1.22,-.27))
			carry_shot=true
		if game.rural_life.delivery.delivered==4 and game.rural_life.delivery.phase=="idle":done=true;break
	# Inventory credit is authoritative immediately; the normal population
	# copy runs at2Hz and the visual then blends out. Observe that real cleanup
	# within one second, without replacing any copied state for the test.
	var cleared:=false
	for tick in 60:
		await physics_frame
		var prop: Node3D=owner.get_node_or_null("CarriedFlourSack")
		if owner.food_carried==0 and prop!=null and not prop.visible:cleared=true;break
	check("photographed goods reach a staffed counter before their one credit",done and work_shot and carry_shot and game.rural_life._trip_vehicle().cargo_manifest().size()==5 and cleared,{"delivery":game.rural_life.delivery.diagnostics(),"visual_cleanup":cleared})
	await finish()

func finish() -> void:
	var passed:=checks.all(func(row):return bool(row.passed))
	var report:={"passed":passed,"checks":checks,"views":views,"engine":Engine.get_version_info().string,"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"wall_seconds":float(Time.get_ticks_msec()-started_msec)/1000.0,"scope":"Actual assembled main world, real homes-to-work route and finite pickup delivery; observer/camera/clock staged and poses frozen only during photographs. No NPC-position or inventory staging; not A35 performance."}
	var file:=FileAccess.open("res://build/rural-life-render.json",FileAccess.WRITE);file.store_string(JSON.stringify(report,"\t"));file.close()
	RenderingServer.render_loop_enabled=true
	game.queue_free();await frames(12)
	print("OROM_RURAL_LIFE_RENDER_"+("OK" if passed else "FAIL")+" "+str(checks.size()))
	quit(0 if passed else 1)
