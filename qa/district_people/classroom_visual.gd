extends SceneTree
## Renderer regression fixture: real stock school scene + real scheduled students,
## controlled indoor lighting/camera. Not a capture of the full OROM town.
const R:=preload("res://game/people/school_room.gd")
const Pool:=preload("res://game/people/people_art.gd")
const Calendar:=preload("res://game/people/district_schedule.gd")
const School:=preload("res://assets/school/school_site.gd")
func _initialize()->void:run.call_deferred()
func run()->void:
	var out:=OS.get_environment("OROM_CAPTURE")
	var s:=Node3D.new();root.add_child(s)
	root.size=Vector2i(1280,720)
	var env:=WorldEnvironment.new();env.environment=Environment.new()
	env.environment.background_mode=Environment.BG_COLOR;env.environment.background_color=Color("#889aa8")
	env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color=Color("#d8dce0");env.environment.ambient_light_energy=.90
	s.add_child(env)
	var light:=DirectionalLight3D.new();light.rotation_degrees=Vector3(-56.,-38.,0.);light.light_energy=1.2;light.light_color=Color("#fff1d7");s.add_child(light)
	var sc:=School.new();s.add_child(sc)
	var cam:=Camera3D.new();s.add_child(cam);cam.position=Vector3(5.55,1.70,2.85);cam.look_at(Vector3(-2.0,1.12,-.65),Vector3.UP)
	cam.current=true;cam.fov=66.;sc.set_camera_sources([cam]);sc.update_for_observer(cam.position)
	var room:=R.new();s.add_child(room);room.configure(sc,Pool.new());room.set_observer(cam.position)
	var arr:=[]
	for p:Dictionary in Calendar.PEOPLE.data:
		if Calendar.at(p,483).activity=="class":arr.append(p)
	for j in 240:
		room.draw_class(arr,{},483);await process_frame
		if j>25 and room.seated_count==24 and room.near_seats.size()>=1 and sc.get_node_or_null("SchoolNear"):break
	for i in 5:RenderingServer.force_draw(false,1./60.);await process_frame
	var im:=root.get_texture().get_image();var err:=im.save_png(out.path_join("fixture-classroom.png"))
	print("PEOPLE_FIXTURE seats=",room.seated_count," near=",room.near_seats.size()," groups=",room.batches.size()," png=",err," resolution=",im.get_size()," draws=",root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)," prim=",root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
	s.free();await process_frame;quit(0 if err==OK else 1)
