extends SceneTree
## Logical-catalog persistence, not a claim of 21 placed gameplay vehicles.
## Real Main, WorldSave, SUV and pickup bodies, disk and ENet at loopback.
const Scene=preload("res://game/main.tscn")
const Save=preload("res://game/world_save.gd")
const Fleet=preload("res://game/fleet_checkpoint.gd")
const SUV=preload("res://game/village_vehicle.gd")
const Pickup=preload("res://game/rural_pickup.gd")
var game:Node3D
var save:Node
var path:String
var checks:Array[Dictionary]=[]

# Synthetic supplier exercises the same pre-disk function as ProductWorld.
class Provider extends RefCounted:
	var supplied:Variant
	func additional_fleet_catalog() -> Variant:
		return supplied

func _initialize() -> void:
	_run.call_deferred()

func check(label:String,ok:bool) -> void:
	checks.append({"test":label,"passed":ok})
	print(("PASS " if ok else "FAIL ")+label)

func catalog() -> Array:
	var rows:Array=[]
	var kinds:=["suv","utility_pickup","sedan","hatchback","pass_wagon","minibus","light_truck"]
	for i in 18:
		var kind:String=kinds[i%kinds.size()]
		rows.append({"id":"qa_car_%02d"%i,"owner":"qa_owner_%02d"%i,"home":"qa_home_%02d"%i,"kind":kind,
			"at":Vector2(-35+(i%6)*14,38+floori(i/6.0)*24),"yaw":.35,"door_count":6,
			"ground_clearance":.68 if kind=="utility_pickup" else .66,"since":2 if i==17 else 1})
	return rows

func body(spec:Dictionary) -> RigidBody3D:
	var car:RigidBody3D=Pickup.new() if spec.kind=="utility_pickup" else SUV.new()
	car.configure_owned(spec,game._shore_height,game.climate)
	car.audio_enabled=false
	car.freeze=true
	game.add_child(car)
	return car

func wait_restore() -> bool:
	var end:=Time.get_ticks_msec()+20000
	while not save._pending.is_empty() and Time.get_ticks_msec()<end:await process_frame
	return save._pending.is_empty() and save.last_error.is_empty()

func mount(definitions:Array,revision:int,from_disk:=true) -> bool:
	if game.world_save!=null:game.world_save.free()
	save=Save.new()
	save.path=path
	var ok:bool=definitions.is_empty() or save.register_fleet(definitions,revision)
	game.world_save=save
	game.add_child(save)
	game.inspection=not from_disk
	save.setup(game)
	game.inspection=true
	await wait_restore()
	return ok

func rejected(source:Dictionary,label:String) -> void:
	var before:Vector3=game.player.global_position
	var row:Dictionary=save.saved_vehicle("qa_car_00")
	check(label,not save.restore_state(source) and save._pending.is_empty() and game.player.global_position==before and save.saved_vehicle("qa_car_00")==row)

func _run() -> void:
	path="user://fleet-qa-"+str(Time.get_ticks_usec())+".save"
	game=Scene.instantiate()
	game.inspection=true
	root.add_child(game)
	game.frame_sampling_active=false
	game.rural_life.delivery.enabled=false
	for i in 20:await physics_frame
	var defs:=catalog()
	var offered:=Provider.new()
	var shared:=defs.duplicate(true)
	shared[2].owner="fleet_pool"
	shared[2].default_access=true
	offered.supplied={"definitions":shared,"revision":2}
	var probe:=Save.new()
	check("trusted provider binds only explicit shared access",probe._configure_provider(offered) and probe.saved_vehicle("qa_car_02").access and not probe.saved_vehicle("qa_car_00").access)
	probe.free()
	shared[2].owner="private_owner"
	probe=Save.new()
	check("private vehicle cannot receive shared default rights",not probe._configure_provider(offered) and probe.diagnostics().disk_write_blocked)
	probe.free()
	offered.supplied={"definitions":defs,"revision":"2"}
	probe=Save.new()
	check("malformed provider keeps disk read-only",not probe._configure_provider(offered) and probe.diagnostics().disk_write_blocked)
	probe.free()
	var legacy:Dictionary=game.world_save.capture_state()
	legacy.erase("fleet_extension")
	legacy.erase("ridge_revision")
	legacy.player.position=Vector3(144,97.771745+.015,1958)
	legacy.cars[3].access=true
	legacy.cars[3].doors[1]=true
	var original:=Save.write_file(path,legacy)
	var legacy_bytes:=FileAccess.get_file_as_bytes(path)
	var ready:bool=await mount(defs.slice(0,17),1)
	check("source16 v2 checkpoint restores before any extra is streamed",original==OK and ready and save.restores==1 and save.last_error.is_empty() and legacy_bytes==FileAccess.get_file_as_bytes(path))
	check("prior ridge migration, original doors and loan survive",absf(game.player.global_position.y-112.0)<.12 and game.products.fleet[3].guest_access and game.products.fleet[3].doors[1].is_open)
	var first:Dictionary=save.capture_state()
	if not first.has("fleet_extension"):
		push_error("Catalog not attached")
		quit(1)
		return
	check("four original slots plus 17 logical records",game.products.fleet.size()==4 and first.cars.size()==4 and first.fleet_extension.vehicles.size()==17 and save._valid(first))
	check("unchanged original vehicle identities and ordering",first.cars.map(func(c):return c.id)==Fleet.BASE_IDS)
	check("catalog registration locked before runtime",not save.register_fleet(defs,2))
	var bad:=defs.duplicate(true)
	bad[0].id=bad[1].id
	check("duplicate catalog id rejected",not Fleet.new().configure(bad,2))
	bad=defs.duplicate(true)
	bad[0].id="beach"
	check("base slot cannot be shadowed",not Fleet.new().configure(bad,2))
	bad=defs.duplicate(true)
	bad[0].at=Vector2(INF,0)
	check("nonfinite default rejected",not Fleet.new().configure(bad,2))
	bad=defs.duplicate(true)
	bad.resize(61)
	check("allocation cap on catalog enforced",not Fleet.new().configure(bad,2))
	var car:=body(defs[0])
	var truck:=body(defs[1])
	check("real SUV and pickup attach, duplicate bind denied",save.attach_vehicle(car) and save.attach_vehicle(truck) and not save.attach_vehicle(car))
	car.global_position+=Vector3(1.25,.1,0)
	car.set_guest_access(true)
	car.doors[2].is_open=true
	car.doors[2].fraction=1.0
	var pose:=car.global_transform
	var cargo:=[{"slot":1,"item_id":"qa_pears","mass_kg":125.0,"label":"Нок"}]
	check("real pickup accepts a private cargo manifest",truck.restore_cargo_manifest(cargo))
	check("detach captures offscreen pose and cargo",save.detach_vehicle(car) and save.detach_vehicle(truck) and not save.detach_vehicle(car) and save.saved_vehicle(defs[0].id).transform==pose and save.saved_vehicle(defs[1].id).cargo==cargo)
	car.free()
	truck.free()
	var copy:Dictionary=save.saved_vehicle(defs[0].id)
	copy.doors[2]=false
	check("logical reads cannot mutate storage",save.saved_vehicle(defs[0].id).doors[2])
	check("write all records while both bodies are unloaded",save.save_now()==OK and FileAccess.get_file_as_bytes(path+".bak")==legacy_bytes)
	var disk:=Save.read_file(path)
	var reversed:=disk.duplicate(true)
	reversed.fleet_extension.vehicles.reverse()
	var wrote:=Save.write_file(path,reversed)
	var reordered:=defs.duplicate(true)
	reordered.reverse()
	ready=await mount(reordered,2)
	check("reordered catalog and file preserve earlier IDs",wrote==OK and ready and save.restores==1 and save.saved_vehicle(defs[0].id).transform.is_equal_approx(pose) and save.saved_vehicle(defs[0].id).doors[2] and save.saved_vehicle(defs[1].id).cargo==cargo)
	check("only genuinely new IDs initialize from placement",save.capture_state().fleet_extension.vehicles.size()==18 and save.saved_vehicle(defs[17].id).since==2 and not save.saved_vehicle(defs[17].id).access)
	car=body(defs[0])
	truck=body(defs[1])
	check("reactivation restores real transform, loan, panel and mass",save.attach_vehicle(car) and save.attach_vehicle(truck) and car.global_transform.is_equal_approx(pose) and car.guest_access and car.doors[2].is_open and car.doors[2].fraction==1.0 and truck.cargo_manifest()==cargo and absf(truck.mass-2375)<.01)
	var current:Dictionary=save.capture_state()
	for kind in ["unknown","duplicate","missing","owner","kind","panel","access","future","old_extra","nonfinite","shear","overweight","foreign_field","base_swap"]:
		var forged:=current.duplicate(true)
		var rows:Array=forged.fleet_extension.vehicles
		match kind:
			"unknown":rows[0].id="not_in_catalog"
			"duplicate":rows[0]=rows[1].duplicate(true)
			"missing":rows.remove_at(0)
			"owner":rows[0].owner="someone_else"
			"kind":rows[0].kind="minibus"
			"panel":rows[0].doors.pop_back()
			"access":rows[0].access=1
			"future":forged.fleet_extension.revision=3
			"old_extra":forged.fleet_extension.revision=1
			"nonfinite":rows[0].transform=Transform3D(Basis.IDENTITY,Vector3(INF,0,0))
			"shear":rows[0].transform=Transform3D(Basis.IDENTITY.scaled(Vector3(2,.5,1)),pose.origin)
			"overweight":rows[1].cargo[0].mass_kg=251.0
			"foreign_field":rows[0].custom=true
			"base_swap":forged.cars.reverse()
		rejected(forged,"reject "+kind+" atomically")
	var before:=FileAccess.get_file_as_bytes(path)
	car.set_meta("owner_id","not_the_owner")
	check("active identity mismatch cannot autosave or detach",save.save_now()==ERR_INVALID_DATA and not save.detach_vehicle(car) and before==FileAccess.get_file_as_bytes(path))
	car.set_meta("owner_id",defs[0].owner)
	var lan:Node=game.products.lan
	var port:=38500+OS.get_process_id()%9000
	var joined:int=lan.join("127.0.0.1","Санҷиш",port)
	check("ENet Join locks private permissions",joined==OK and save._remote and not car.guest_access and not truck.guest_access)
	car.global_position+=Vector3(4,0,0)
	truck.set_guest_access(true)
	check("guest cannot write position or grant",save.save_now()==ERR_UNAVAILABLE and before==FileAccess.get_file_as_bytes(path))
	lan.leave()
	var done:bool=await wait_restore()
	check("cancelled Join restores offline position, loan and cargo",done and car.guest_access and not truck.guest_access and car.global_transform.is_equal_approx(pose) and truck.cargo_manifest()==cargo)
	var hosted:int=lan.host("Санҷиш",port)
	check("real host starts isolated from private permissions",hosted==OK and not car.guest_access)
	truck.set_guest_access(true)
	var saved:bool=save.save_now()==OK
	var records:Array=Save.read_file(path).fleet_extension.vehicles
	check("host checkpoint excludes a transient grant",saved and records[0].access and not records[1].access)
	check("detach and reattach during host keeps grants private",save.detach_vehicle(truck) and save.attach_vehicle(truck) and not truck.guest_access)
	lan.leave()
	check("leaving host restores private loan and resets network access",car.guest_access and not truck.guest_access and lan.state=="offline" and lan._enet==null)
	check("active subset can unload after session",save.detach_vehicle(car) and save.detach_vehicle(truck))
	car.free()
	truck.free()
	before=FileAccess.get_file_as_bytes(path)
	var abandoned:=body(defs[0])
	var attached:bool=save.attach_vehicle(abandoned)
	abandoned.free()
	check("unexpected body loss blocks destructive autosave",attached and save.save_now()==ERR_INVALID_DATA and before==FileAccess.get_file_as_bytes(path))
	ready=await mount(defs.slice(0,17),1)
	save._process(46.0)
	check("future roster cannot be downgraded by timer or save",ready and save.restores==0 and save.save_now()==ERR_UNAVAILABLE and before==FileAccess.get_file_as_bytes(path))
	var bare:=Save.new()
	bare.path=path
	bare.game=game
	bare._load_checkpoint() # deliberately model an older binary without a provider
	bare._process(46.0)
	check("missing registration cannot strip the extension",bare.restores==0 and bare.save_now()==ERR_UNAVAILABLE and before==FileAccess.get_file_as_bytes(path))
	bare.free()
	save.enabled=false
	game.soundscape.shutdown()
	var deadline:=Time.get_ticks_msec()+1800
	while not game.soundscape.playbacks_retired() and Time.get_ticks_msec()<deadline:await process_frame
	var ok:=checks.all(func(item):return item.passed)
	game.queue_free()
	for i in 12:await physics_frame
	var report:=FileAccess.open("res://build/fleet-checkpoint.json",FileAccess.WRITE)
	report.store_string(JSON.stringify({"passed":ok,"checks":checks,"engine":Engine.get_version_info().string},"\t"))
	report.close()
	print("OROM_FLEET_CHECKPOINT_"+("OK" if ok else "FAIL")+" checks="+str(checks.size()))
	quit(0 if ok else 1)
