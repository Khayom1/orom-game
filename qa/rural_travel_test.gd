extends SceneTree
## Continuous full-product travel after one disclosed initial vehicle placement.
## Steering/throttle/brake are real shipped keyboard and multitouch inputs.
const Scene=preload("res://game/main.tscn")
const Layout=preload("res://game/rural_layout.gd")
var game:Node3D
var car:RigidBody3D
var checks:Array[Dictionary]=[]
var path:Array[Vector3]=[]
var segment:=0
var gas:=false
var braking:=false
func _initialize() -> void:_run.call_deferred()
func check(label:String,ok:bool,detail:Variant="") -> void:
	checks.append({"test":label,"passed":ok,"detail":detail});print(("PASS " if ok else "FAIL ")+label+" "+str(detail))
func frames(n:int) -> void:
	for i in n:await physics_frame
func key(code:Key,pressed:bool) -> void:
	var event:=InputEventKey.new();event.physical_keycode=code;event.pressed=pressed;Input.parse_input_event(event);Input.flush_buffered_events()
func touch(at:Vector2,pressed:bool) -> void:
	var event:=InputEventScreenTouch.new();event.index=81;event.position=at;event.pressed=pressed;root.push_input(event,true)
func steer_input(value:float) -> void:
	var event:=InputEventScreenDrag.new();event.index=81;event.position=Vector2(140+value*96,570);event.relative=Vector2.ZERO;root.push_input(event,true)
func route_data() -> Dictionary:
	var p:=Vector2(car.position.x,car.position.z)
	while segment<path.size()-2:
		var a:=Vector2(path[segment].x,path[segment].z);var b:=Vector2(path[segment+1].x,path[segment+1].z)
		if (p-a).dot(b-a)>(b-a).length_squared():segment+=1
		else:break
	var a:=Vector2(path[segment].x,path[segment].z);var b:=Vector2(path[segment+1].x,path[segment+1].z)
	var ratio:=clampf((p-a).dot(b-a)/maxf((b-a).length_squared(),.01),0,1)
	var along:=a.distance_to(b)*ratio
	var remaining:=a.distance_to(b)-along
	for i in range(segment+1,path.size()-1):remaining+=path[i].distance_to(path[i+1])
	var wanted:=along+clampf(3.2+car.movement_speed()*.65,3.2,7.0)
	var target:Vector3=path.back()
	for i in range(segment,path.size()-1):
		var length:=path[i].distance_to(path[i+1])
		if wanted<=length:target=path[i].lerp(path[i+1],wanted/length);break
		wanted-=length
	return {"target":target,"remaining":remaining,"error":p.distance_to(a.lerp(b,ratio))}
func _run() -> void:
	root.size=Vector2i(1280,720)
	game=Scene.instantiate();game.inspection=true;root.add_child(game);game.frame_sampling_active=false;Engine.max_fps=0
	game.player.enabled=false;game.player.set_physics_process(false)
	path.assign(Layout.ROADS[0].points.slice(1,15))
	game.player.position=path[0]+Vector3(3,.06,0)
	game._update_rural_observers()
	var until:=Time.get_ticks_msec()+30000
	while not game.world_stream.is_area_ready(path[0],12) and Time.get_ticks_msec()<until:await process_frame
	check("initial rural ground is loaded before physical vehicle placement",game.world_stream.is_area_ready(path[0],12))
	car=game.products.fleet[0];car.freeze=true;car.global_position=path[0]+Vector3.UP*.70;car.rotation=Vector3(0,PI,0);car.linear_velocity=Vector3.ZERO;car.angular_velocity=Vector3.ZERO
	car.freeze=false;car.set_meta("stream_frozen",false)
	await frames(150)
	var door_at:Vector3=car.global_transform*Vector3(-1.7,0,.1);door_at.y=game._walk_height(door_at.x,door_at.z)+.045
	game.player.position=door_at;game.player.reset_motion();game.player.set_physics_process(true);game.player.enabled=true
	await frames(4)
	check("player requests the real driver door after a disclosed setup cut",car.doors[0].use(game.player,&"vehicle_enter"))
	await frames(100)
	check("actual entry animation activates the shipped driver HUD",game.products.seat==0 and game.controls.driver_controls and not game.products.transition)
	touch(Vector2(140,570),true)
	var travelled:=0.0;var maximum_step:=0.0;var maximum_error:=0.0;var supported:=0;var driving:=0;var bridges_seen:Array[String]=[]
	var saw_bogiston:=false;var saw_chashmasor:=false;var unloaded_bogiston:=false
	var last:Vector3=car.position
	var peak_cells:=0;var peak_physics:=0;var longest_build:=0.0
	for tick in 24000:
		var data:=route_data()
		var local:Vector3=car.global_basis.inverse()*(data.target-car.position)
		var curvature:=2*local.x/maxf(local.x*local.x+local.z*local.z,1)
		var turn:=clampf(atan(2.97*curvature)/lerpf(.52,.26,clampf(car.movement_speed()/16,0,1)),-1,1)
		var desired:=minf(6.0,sqrt(1.25/maxf(absf(curvature),.025)))
		desired=minf(desired,sqrt(maxf(0,data.remaining-.7)*2.5))
		if car.streaming_blocked:desired=0
		var accelerate:bool=car.speed_mps<desired-.12 and desired>.1
		var brake:bool=car.speed_mps>desired+.25 or desired<.1
		if accelerate!=gas:gas=accelerate;key(KEY_W,gas)
		if brake!=braking:braking=brake;key(KEY_SPACE,braking)
		steer_input(turn)
		await physics_frame
		var step:float=car.position.distance_to(last);last=car.position;travelled+=step;maximum_step=maxf(maximum_step,step)
		maximum_error=maxf(maximum_error,data.error)
		if car.movement_speed()>.3:
			driving+=1
			if car.wheel_contacts.all(func(value):return value):supported+=1
		for definition:Dictionary in Layout.BRIDGES:
			if car.position.distance_to(definition.center)<12 and str(definition.id) not in bridges_seen:bridges_seen.append(str(definition.id))
		saw_bogiston=saw_bogiston or game.rural_world.sites.has("bogiston")
		saw_chashmasor=saw_chashmasor or game.rural_world.sites.has("chashmasor")
		unloaded_bogiston=unloaded_bogiston or (saw_bogiston and not game.rural_world.sites.has("bogiston") and car.position.z>1300)
		if tick%120==0:
			var stream:Dictionary=game.world_stream.diagnostics();peak_cells=maxi(peak_cells,stream.resident_cells);peak_physics=maxi(peak_physics,stream.physics_cells)
		if tick%1200==0:print("TRAVEL ",tick," ",car.position," remaining=",data.remaining," speed=",car.speed_mps," error=",data.error)
		if data.remaining<1.4 and car.movement_speed()<.32:break
		if maximum_step>.7 or data.error>8:break
	key(KEY_W,false);key(KEY_SPACE,true);touch(Vector2(140,570),false);await frames(100);key(KEY_SPACE,false)
	check("one continuous input-driven trip reaches the second rural village",car.position.distance_to(path.back())<3.0 and travelled>1400,{"position":car.position,"travelled_m":travelled,"route_goal":path.back()})
	check("travel contains no post-spawn position or velocity jumps",maximum_step<.25,maximum_step)
	check("both villages stream in and the first unloads after departure",saw_bogiston and saw_chashmasor and unloaded_bogiston)
	check("all four tyres remain supported through hills and all three real bridges",driving>1000 and float(supported)/maxi(driving,1)>.975 and bridges_seen.size()==Layout.BRIDGES.size(),{"contact_ratio":float(supported)/maxi(driving,1),"bridges":bridges_seen})
	check("actual steering stays on the surveyed road",maximum_error<3.1,maximum_error)
	check("terrain residency remains bounded across the whole trip",peak_cells<=384 and peak_physics<=240,{"resident":peak_cells,"physics":peak_physics})
	game.products.handle_action(&"exit_vehicle");await frames(120)
	check("safe exit restores normal controls at destination",game.products.seat==-1 and not game.controls.vehicle_mode and game.player.is_on_floor())
	var ok:=checks.all(func(item):return item.passed)
	var file:=FileAccess.open("res://build/rural-travel.json",FileAccess.WRITE);file.store_string(JSON.stringify({"passed":ok,"checks":checks,"scope":"Full native main scene; one disclosed spawn placement then continuous real keyboard/multitouch inputs, engine tyre physics and streaming. Fixed simulation time is not hardware FPS."},"\t"));file.close()
	game.queue_free();await frames(14);print("OROM_RURAL_TRAVEL_"+("OK" if ok else "FAIL"));quit(0 if ok else 1)
