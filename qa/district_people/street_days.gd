extends SceneTree
## Stock Solo boot. Only the observer/clock seek between neighborhoods.
## During each slice a real player walks and looks around. No resident is
## created, positioned, assigned an activity, or commanded by the test.
const POSES:=[
	["Ёзғанд",Vector3(-145,0,-16.6),Vector3(-115,0,-19.7)],
	["Деҳбаланд",Vector3(-327.47,0,382.59),Vector3(-375,0,404)],
	["Панҷ",Vector3(3042.9,0,5507.4),Vector3(2995.9,0,5545.)],
	["Бозори Панҷ",Vector3(2860.75,0,5558.08),Vector3(2865.87,0,5576.29)]]
var bad:=0
var game:Node
var session:CanvasLayer
var market:Node3D
var district:Node3D
var cam:Camera3D
func _initialize()->void:run.call_deferred()
func ticks(n:int)->void:
	for i in n:await physics_frame
func check(ok:bool,why:String)->void:
	if not ok:bad+=1;printerr("STREET_QA_FAIL ",why)
func run()->void:
	root.size=Vector2i(1280,720);RenderingServer.set_render_loop_enabled(false)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"));await ticks(6)
	game=current_scene;game.find_child("SoloButton",true,false).pressed.emit()
	for i in 2400:
		await physics_frame
		if is_instance_valid(game.session) and not game._loading and game.session.active() and game.session.fleet.parking_ready:break
	if not is_instance_valid(game.session) or game._loading or not game.session.active():printerr("STREET_QA title");quit(2);return
	session=game.session;market=session.world.get_node("DistrictMarketLife");district=market.get_node("DistrictResidents")
	cam=Camera3D.new();cam.fov=65.;session.viewport.add_child(cam)
	for place:Array in POSES:
		var shown:={};var moving:={};var visible_meters:=0.
		for m in [510,750,1020]:
			var near:Vector3=place[1];var dir:Vector3=(Vector3(place[2])-near).normalized()
			var p:=Vector3(near.x,session.world.visit_floor_at(near.x,near.z)+.15,near.z)
			session.visitor.reset_motion();session.visitor.global_position=p;session.visitor.last_safe_position=p;session.world.set_visit_focus(p)
			session.visitor.yaw=atan2(-dir.x,-dir.z);market.clock.elapsed=float(m-476)
			cam.make_current();cam.global_position=p+Vector3.UP*1.51;cam.look_at(cam.global_position+dir)
			await ticks(100)
			var previous:={};var sample:={};var near_dups:=0;var fastest:=0.
			var start:Vector3=session.visitor.global_position
			# Approach on foot for 12 s; check both sides and look back, as a
			# player can. Each camera transform follows actual physics movement.
			session.visit_controls.move_vector=Vector2(0,-.45)
			for k in 32:
				var phi:=float(k)*TAU/31.
				cam.global_position=session.visitor.global_position+Vector3.UP*1.53
				cam.look_at(cam.global_position+dir.rotated(Vector3.UP,phi)*20.-Vector3.UP*.82)
				await ticks(24)
				var now:={};var lease:={}
				for id:String in district.walkers:
					var b:CharacterBody3D=district.walkers[id];if not is_instance_valid(b) or not is_instance_valid(b.body_art):continue
					var at:=b.global_position
					if lease.has(b.get_instance_id()) or district.taxi_claims.has(id):near_dups+=1
					lease[b.get_instance_id()]=id
					now[id]=[at,b.get_instance_id()]
					if not district.stream_visible(at):continue
					sample[id]=true;shown[id]=true
					if previous.has(id) and previous[id][1]==b.get_instance_id():
						var delta:=Vector2(at.x,at.z).distance_to(Vector2(previous[id][0].x,previous[id][0].z))
						fastest=maxf(fastest,delta/.4)
						if delta>.10 and b.is_on_floor():
							moving[id]=true;visible_meters+=delta
							check((""!=b.activity),"nameless task")
							if b.activity=="neighborhood_walk":check(b.has_meta("street_id") and b.has_meta("home_id"),"missing house/road")
				previous=now
			session.visit_controls.move_vector=Vector2.ZERO
			print("STREET_WALK ",place[0]," t=",m," observer_m=",snappedf(start.distance_to(session.visitor.global_position),.01)," visible=",sample.size()," peak_mps=",snappedf(fastest,.01)," duplicates=",near_dups)
			check(near_dups==0 and fastest<3.6,"duplicate or teleport "+String(place[0]))
		print("STREET_REGION ",place[0]," visible=",shown.size()," moving=",moving.size()," visible_m=",snappedf(visible_meters,.01)," ids=",moving.keys())
		check(not moving.is_empty(),"zero actual visible moving people "+String(place[0]))
	print("STREET_NATIVE_DONE failed=",bad," commute_mounts=",district.street.source_m," outing_mounts=",district.street.source_h)
	game.queue_free();await process_frame;quit(1 if bad>0 else 0)
