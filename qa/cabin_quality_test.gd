extends SceneTree
## Actual original SUV/pickup and existing signal path. No new vehicle forces.
const Vehicle=preload("res://game/vehicle.gd")
const Pickup=preload("res://game/rural_pickup.gd")
const Instruments=preload("res://game/vehicle_instruments.gd")
const SOURCES=["game/vehicle.gd","game/vehicle_instruments.gd","game/rural_pickup.gd","assets/vehicles/sarband_4x4.glb","assets/rural_vehicle/rural_pickup.glb","assets/vehicles/instruments/dial_faces.svg","tools/cabin_quality_assets.py","tools/cabin_quality_model_patch.py","tools/build_vehicle.py","tools/build_rural_pickup.py","qa/cabin_quality_test.gd"]
var checks:Array[Dictionary]=[]
var world:Node3D
var before:Dictionary

func _initialize() -> void:_run.call_deferred()
func check(title:String,ok:bool,detail:Variant=null)->void:
	checks.append({"test":title,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+title+" "+str(detail))
func frames(count:int)->void:
	for i in count:await physics_frame
func hashes()->Dictionary:
	var result:Dictionary={}
	for path in SOURCES:result[path]=FileAccess.get_sha256("res://"+path)
	return result
func expected_angle(kph:float,maximum:float)->float:
	return deg_to_rad(125.0-clampf(kph/maximum,0,1)*250.0)
func angle_matches(needle:Node3D,angle:float)->bool:
	return absf(angle_difference(needle.rotation.z,angle))<0.00001

func _run()->void:
	before=hashes();Engine.max_fps=120
	world=Node3D.new();root.add_child(world)
	var ground:=StaticBody3D.new();world.add_child(ground)
	var shape:=CollisionShape3D.new();var box:=BoxShape3D.new()
	box.size=Vector3(100,1,240);shape.shape=box;shape.position.y=-0.5;ground.add_child(shape)
	var car:=Vehicle.new();car.audio_enabled=false;car.position=Vector3(0,0.70,10);car.configure(func(_x:float,_z:float)->float:return 0.0);world.add_child(car)
	var pickup:=Pickup.new();pickup.audio_enabled=false;pickup.position=Vector3(8,0.70,10);pickup.configure(func(_x:float,_z:float)->float:return 0.0);world.add_child(pickup)
	await frames(90)
	check("SUV and inherited pickup instantiate physical instruments",car.instruments!=null and pickup.instruments!=null and car.art!=null and pickup.art!=null)
	check("parked engine-off tachometer rests at zero",car.instruments.rpm==0 and angle_matches(car.rpm_needle,expected_angle(0,6000)))
	check("printed scale and rounded lip are shared across both original cars",car.instruments.faces.mesh==pickup.instruments.faces.mesh and car.instruments.bezels.mesh==pickup.instruments.bezels.mesh and car.speed_needle.mesh==pickup.speed_needle.mesh)
	var alignment:=true
	for vehicle in [car,pickup]:
		alignment=alignment and vehicle.instruments.position==Vector3.ZERO and vehicle.instruments.speed_needle.position.distance_to(Vector3(-.59,.62,-.4690))<.00001 and vehicle.instruments.rpm_needle.position.distance_to(Vector3(-.39,.62,-.4690))<.00001
	check("both original models retain authored instrument centres and cabin alignment",alignment)
	var d:Dictionary=car.instruments.diagnostics()
	check("physical cluster bounded to1302triangles four opaque draws and shared512x256atlas",d.triangles==1302 and d.mesh_instances==4 and d.atlas_size==Vector2i(512,256),d)
	var atlas_image:Image=Instruments.ATLAS.get_image()
	check("imported atlas has bounded real mipmaps for distant readability",atlas_image!=null and atlas_image.has_mipmaps() and atlas_image.get_data_size()<=699052,{"mipmap_count":atlas_image.get_mipmap_count() if atlas_image!=null else -1,"image_bytes":atlas_image.get_data_size() if atlas_image!=null else -1})
	var bounded:=true
	for child in car.instruments.get_children():
		bounded=bounded and child is MeshInstance3D and child.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and child.visibility_range_end==8 and child.material_override.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED
	check("no shadow viewport transparency or collision work added",bounded and car.instruments.find_children("*","SubViewport",true,false).is_empty() and car.instruments.find_children("*","CollisionObject3D",true,false).is_empty())
	var guest:=Node3D.new();world.add_child(guest);guest.global_position=car.global_transform*Vector3(-1.65,-.55,0)
	check("ordinary reachable driver entry still starts existing engine",car.board(guest,0) and car.engine_running and car.seat_of(guest)==0)
	await frames(90)
	check("engine idle tachometer reads actual existing RPM",car.instruments.rpm>650 and absf(car.instruments.rpm-car.engine_rpm)<.01 and angle_matches(car.rpm_needle,expected_angle(car.engine_rpm,6000)),car.telemetry())
	car.set_drive_input(.75,0,0);await frames(180)
	# physics_frame is emitted before node physics callbacks. Record that
	# boundary, then sample after the existing vehicle visual callback has run;
	# the strict display equality must hold at the frame actually rendered.
	var at_signal:={"display":car.instruments.diagnostics(),"physical":car.telemetry()}
	await process_frame
	check("driving pointer reads actual tyre-driven speed and engine signal",absf(car.speed_mps)>3 and absf(car.instruments.speed_kph-absf(car.speed_mps)*3.6)<.001 and angle_matches(car.speed_needle,expected_angle(absf(car.speed_mps)*3.6,120)) and absf(car.instruments.rpm-car.engine_rpm)<.01,{"at_physics_signal":at_signal,"after_callbacks":{"display":car.instruments.diagnostics(),"physical":car.telemetry()}})
	var daylight:float=car.instruments.diagnostics().illumination
	car.lights_on=true;await frames(2)
	check("existing headlamp state raises restrained cluster illumination",daylight>0 and car.instruments.diagnostics().illumination>daylight and car.instruments.diagnostics().illumination<.5)
	car.lights_on=false;await frames(2)
	check("lamp-off restores the daylight material without hidden light sources",is_equal_approx(car.instruments.diagnostics().illumination,daylight) and car.instruments.find_children("*","Light3D",true,false).is_empty())
	car.set_drive_input(0,0,1);await frames(240)
	check("existing braking returns actual speed needle to the zero mark",absf(car.speed_mps)<.12 and car.instruments.speed_kph<.45,car.telemetry())
	var target:=car.safe_exit_position(guest,0)
	check("ordinary safe exit switches engine and tach off",target.is_finite() and car.leave(guest) and not car.engine_running)
	await frames(2)
	check("engine-off tach and backlight return to off state",car.instruments.rpm==0 and car.instruments.diagnostics().illumination==0)
	# Pure display boundary checks use the detached display only, never alter
	# the actual vehicle's physical or replicated readings.
	var probe:=Instruments.new();world.add_child(probe)
	probe.set_readings(-10,3000,true,false)
	check("reverse magnitude and half-scaleRPM align with printed calibration",probe.speed_kph==36 and angle_matches(probe.speed_needle,expected_angle(36,120)) and angle_matches(probe.rpm_needle,0))
	probe.set_readings(200,10000,true,true)
	check("overrange saturates at actual printed endpoints",angle_matches(probe.speed_needle,expected_angle(120,120)) and angle_matches(probe.rpm_needle,expected_angle(6000,6000)))
	probe.set_readings(NAN,INF,true,false)
	check("nonfinite display input cannot poison render transforms",probe.speed_kph==0 and probe.rpm==0 and probe.speed_needle.transform.is_finite() and probe.rpm_needle.transform.is_finite())
	check("source and original model hashes unchanged during native run",hashes()==before)
	var passed:=checks.all(func(c:Dictionary)->bool:return c.passed)
	DirAccess.make_dir_recursive_absolute("res://build")
	var result:={"passed":passed,"checks":checks,"sources":before,"source_stable":hashes()==before,"engine":Engine.get_version_info().string,"scope":"Native physicalSUV/pickup signal path and resource budgets, not visual acceptance or A35 performance"}
	FileAccess.open("res://build/cabin-quality.json",FileAccess.WRITE).store_string(JSON.stringify(result,"\t"))
	world.queue_free();await process_frame;await process_frame
	if passed:print("OROM_CABIN_QUALITY_OK")
	quit(0 if passed else 1)
