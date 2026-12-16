extends SceneTree
## Native Main handset → permission → wagon → drive. The three approaches
## use placements; village NPC decisions held for repeatability. No seat, access, speed or save edits.
const Scene = preload("res://game/main.tscn")
var game: Node3D
var phone: Node
var checks: Array[Dictionary] = []
var failures := 0

func _initialize() -> void: run.call_deferred()

func check(label: String, ok: bool, data: Variant="") -> void:
	checks.append({"test":label,"passed":ok,"data":data})
	if not ok: failures += 1
	print(("PASS " if ok else "FAIL ")+label+" "+str(data))

func frames(n: int) -> void:
	for i in n: await physics_frame

func tap(x: float, y: float) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 14
	event.position = phone.focus_camera.unproject_position(phone.screen_to_global(Vector2(x,y)))
	event.pressed = true
	phone.handle_input(event)
	event.pressed = false
	phone.handle_input(event)
	await frames(16)

func button(id: StringName, hold := 2) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 6
	event.position = game.controls.action_centers()[id]
	event.pressed = true
	game.controls._input(event)
	await frames(hold)
	event.pressed = false
	game.controls._input(event)

func place(at: Vector3, target: Vector3) -> void:
	game.player.global_position = at
	game.player.reset_motion()
	await frames(20)
	var d: Vector3 = target-game.player.camera.global_position
	game.player.yaw = atan2(-d.x,-d.z)
	game.player.pitch = clampf(asin(d.normalized().y),-1.18,0.68)
	await frames(16)
	game.interaction.refresh_context()

func route(id: String, at: Vector3) -> bool:
	var map: Control = phone.ui._map
	if not is_instance_valid(map) or map.destination!=id: return false
	var viewport := Rect2(Vector2.ZERO,map.size).grow(-30)
	for point in map.points:
		if point.id!=id: continue
		var origin: Vector3 = game.player.global_position
		return point.position.distance_to(at)<1 and viewport.has_point(map.world_to_map(
			Vector2(at.x,at.z))) and viewport.has_point(map.world_to_map(Vector2(origin.x,origin.z)))
	return false

func run() -> void:
	Engine.max_fps = 0
	root.size = Vector2i(1280,720)
	game = Scene.instantiate()
	game.inspection = true
	root.add_child(game)
	await frames(40)
	var products: Node = game.products
	phone = products.phone
	var cars: Array = products.fleet
	var wagon: RigidBody3D = cars[2]
	var lender: Node3D = products._owner_by_id("bahrom")
	for person in game.village.humans: person.set_physics_process(false)
	game.village.set_process(false)
	game._handle_action(&"phone")
	await frames(34)
	phone.set_focus(true)
	await frames(4)
	await tap(70,407)
	check("Handset screen ray opens Maps",phone.ui.current_app=="maps",phone.ui.current_app)
	if not is_instance_valid(phone.ui._map):
		await finish()
		return
	await tap(394,905)
	check("Original beach shortcut retained",phone.ui._map.destination=="vehicle")
	await tap(296,88)
	var page: Control = phone.ui.get("_fleet_page")
	check("Touch opens four actual fleet rows",is_instance_valid(page) and page._rows.size()==4)
	if not is_instance_valid(page):
		await finish()
		return
	var ids: Array = page._rows.map(func(row): return row.car.get_meta("vehicle_id"))
	check("Original order and IDs",ids==["beach","family_01_car","family_03_car","bogiston_pickup"],ids)
	var titles: Array = []
	var contained := true
	var controls: Array[Rect2] = []
	for node in page.get_children():
		if node is Label and node.text.begins_with("«"): titles.append(node.text)
		if node is Button or node is Label:
			var bounds: Rect2 = node.get_rect()
			if not Rect2(Vector2.ZERO,page.size).encloses(bounds):
				print("OVERFLOW ",node.text," ",bounds)
				contained = false
			if node is Button:
				for prev in controls:
					if bounds.intersects(prev) or bounds.end.y>948:
						print("OVERLAP ",node.text," ",bounds)
						contained = false
				controls.append(bounds)
	check("Three model names in handset bounds",contained and titles.size()==4 and titles[0]==titles[1]
		and "Гузар" in titles[2] and "Деҳқон" in titles[3],titles)
	await tap(125,365)
	check("Beach row keeps old public vehicle pin",route("vehicle",cars[0].global_position))
	await tap(296,88)
	await tap(125,530)
	check("Navruz row does not select the identical public model",route("vehicle:family_01_car",cars[1].global_position))
	await tap(296,88)
	await tap(335,530)
	check("Navruz owner button targets the right lender",route("fleet-owner:navruz",products._owner_by_id("navruz").global_position))
	await tap(296,88)
	await tap(335,860)
	var aziz_at: Vector3 = game.rural_life.records["bog_aziz"].position
	check("Distant owner tracked with pickup still asleep",route("fleet-owner:bog_aziz",aziz_at)
		and cars[3].freeze and products._owner_by_id("bog_aziz")==null,aziz_at)
	await tap(296,88)
	await tap(296,88)
	check("Back preserves owner route",route("fleet-owner:bog_aziz",aziz_at))
	await tap(296,88)
	await tap(124,860)
	check("Pickup button frames both ends",route("vehicle:bogiston_pickup",cars[3].global_position))
	await tap(296,88)
	await tap(335,695)
	check("Wagon owner route targets real actor",route("fleet-owner:bahrom",lender.global_position))
	check("No remote loans or guest seats",not products._grant_loan(1,"bahrom") and not wagon.guest_access
		and not wagon.can_guest_board(game.player) and products.seat==-1)
	phone.put_away()
	await frames(26)
	game.player.first_person = true
	var driver: Node3D = wagon.doors[0]
	var at: Vector3 = wagon.global_transform*Vector3(-1.7,0,0.1)
	at.y = game._shore_height(at.x,at.z)+0.045
	await place(at,driver.interaction_point())
	await button(&"context")
	check("Unlicensed tap names Bahrom; no seat","Баҳром" in game.subtitle.text
		and not wagon.guest_access and products.seat==-1,game.subtitle.text)
	await place(lender.global_position+Vector3(0,0,2.15),lender.global_position+Vector3.UP*1.05)
	check("Borrow action on actual owner",game.interaction.target==lender and game.interaction.action==&"borrow_vehicle")
	await button(&"context")
	check("Context tap loans only the wagon",wagon.guest_access and not cars[1].guest_access and not cars[3].guest_access)
	game._handle_action(&"phone")
	await frames(38)
	check("After permission, navigation follows wagon",route("vehicle:family_03_car",wagon.global_position))
	phone.set_focus(true)
	await frames(3)
	await tap(296,88)
	page = phone.ui.get("_fleet_page")
	check("Loan replaces owner button with accessible vehicle button",is_instance_valid(page)
		and not page._rows[2].driver.visible and page._rows[2].vehicle.size.x==410)
	await tap(125,695)
	phone.put_away()
	await frames(28)
	await place(at,driver.interaction_point())
	check("Wagon driver door acquired",game.interaction.target==driver and game.interaction.action==&"vehicle_enter",game.interaction.action)
	await button(&"context")
	await frames(115)
	check("Touch enters wagon, no other car",products.seat==0 and products.vehicle==wagon and
		wagon.seat_of(game.player)==0 and not products.transition and cars[1].occupants.is_empty())
	if products.seat!=0:
		await finish()
		return
	var start := wagon.global_position
	await button(&"accelerate",118)
	var distance := start.distance_to(wagon.global_position)
	check("Touch accelerator moves real high-roof wagon",distance>3 and wagon.movement_speed()>2
		and wagon.wheel_contacts.count(true)==4 and wagon.get_meta("vehicle_kind")=="pass_wagon",[distance,wagon.movement_speed()])
	await button(&"brake",125)
	check("Touch brake stops wagon",wagon.movement_speed()<0.12,wagon.movement_speed())
	await button(&"exit_vehicle")
	await frames(85)
	check("Touch exit releases seat",products.seat==-1 and not products.transition and wagon.occupants.is_empty())
	var saved: Dictionary = game.world_save.capture_state()
	check("Unmodified save schema accepts loan",game.world_save._valid(saved) and saved.cars[2].access and saved.cars[2].id=="family_03_car")
	await finish()

func finish() -> void:
	var report := {"engine":Engine.get_version_info().string,"checks":checks,"failures":failures}
	var f := FileAccess.open("res://build/vehicle-directory.json",FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(report,"  ")+"\n"); f.close()
	print("VEHICLE_DIRECTORY ",checks.size()-failures,"/",checks.size())
	game.queue_free()
	await frames(6)
	quit(1 if failures else 0)
